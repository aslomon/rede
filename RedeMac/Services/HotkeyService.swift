import Cocoa
import CoreGraphics
import Observation
import os

private let hotkeyLogger = Logger(subsystem: "app.rede.mac", category: "Hotkeys")

@Observable
@MainActor
final class HotkeyService {
  private var globalFallbackMonitor: Any?
  private var localFallbackMonitor: Any?
  private var eventTap: CFMachPort?
  private var eventTapSource: CFRunLoopSource?
  private var wakeObserver: NSObjectProtocol?
  private var healthTimer: Timer?
  @ObservationIgnored private var lastInputAt = ContinuousClock.now
  private var sleepObserver: NSObjectProtocol?
  private var resignActiveObserver: NSObjectProtocol?
  private var chordActivation: DispatchWorkItem?
  private var input = HotkeyInputState()
  private var queuedEvents: [HotkeyEvent] = []
  private var deliveryScheduled = false

  var isSuspended = false {
    didSet {
      guard isSuspended != oldValue else { return }
      resetInput()
    }
  }
  var onHotkeyEvent: ((HotkeyEvent) -> Void)?
  /// Escape is consumed only while the current run can be aborted.
  var isAbortable: (() -> Bool)?

  func reload(configs: [ModeConfig.ID: HotkeyConfig]) {
    guard configs != input.configs else { return }
    resetInput()
    input.configs = configs
  }

  func start() {
    guard wakeObserver == nil else { return }
    let notifications = NSWorkspace.shared.notificationCenter
    sleepObserver = notifications.addObserver(
      forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.resetInput() }
    }
    wakeObserver = notifications.addObserver(
      forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        self?.resetInput()
        self?.refreshRegistration()
      }
    }
    resignActiveObserver = NotificationCenter.default.addObserver(
      forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, self.eventTap == nil else { return }
        // The local fallback will not see key-up events after focus leaves rede.
        self.resetInput()
      }
    }
    startHealthChecks()
    refreshRegistration()
  }

  private func startHealthChecks() {
    let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.checkInputHealth() }
    }
    timer.tolerance = 0.4
    RunLoop.main.add(timer, forMode: .common)
    healthTimer = timer
  }

  private func checkInputHealth() {
    if let eventTap {
      if !CFMachPortIsValid(eventTap) || !CGEvent.tapIsEnabled(tap: eventTap) {
        hotkeyLogger.info("Restoring inactive keyboard event tap")
        resetInput()
        refreshRegistration()
      }
    } else if AXIsProcessTrusted() { refreshRegistration() }
    guard !isSuspended, input.hasTrackedInput,
      lastInputAt.duration(to: .now) > .milliseconds(250) else { return }
    let previousPending = input.pendingModeID
    let modifiers = CGEventSource.flagsState(.combinedSessionState).hotkeyModifiers
    let events = input.reconcileReleasedKeys(modifiers: modifiers) {
      CGEventSource.keyState(.combinedSessionState, key: $0)
    }
    if previousPending != input.pendingModeID { schedulePendingShortcut() }
    deliver(events)
  }

  func refreshRegistration() {
    guard wakeObserver != nil else { return }
    if let eventTap, CFMachPortIsValid(eventTap) {
      if CGEvent.tapIsEnabled(tap: eventTap) { return }
      CGEvent.tapEnable(tap: eventTap, enable: true)
      if CGEvent.tapIsEnabled(tap: eventTap) { return }
    }

    removeEventTap()
    if startEventTap() {
      removeFallbackMonitors()
      resetInput()
    } else {
      startFallbackMonitors()
    }
  }

  private func startEventTap() -> Bool {
    // One tap preserves ordering between modifier changes and ordinary key events.
    let mask =
      CGEventMask(1 << CGEventType.flagsChanged.rawValue)
      | CGEventMask(1 << CGEventType.keyDown.rawValue)
      | CGEventMask(1 << CGEventType.keyUp.rawValue)
    let callback: CGEventTapCallBack = { _, type, event, refcon in
      guard let refcon else { return Unmanaged.passUnretained(event) }
      let service = Unmanaged<HotkeyService>.fromOpaque(refcon).takeUnretainedValue()
      return MainActor.assumeIsolated {
        service.handleEventTap(type: type, event: event) ? nil : Unmanaged.passUnretained(event)
      }
    }
    guard let tap = CGEvent.tapCreate(
      tap: .cgSessionEventTap,
      place: .headInsertEventTap,
      options: .defaultTap,
      eventsOfInterest: mask,
      callback: callback,
      userInfo: Unmanaged.passUnretained(self).toOpaque()
    ), let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
      return false
    }

    eventTap = tap
    eventTapSource = source
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    return true
  }

  private func handleEventTap(type: CGEventType, event: CGEvent) -> Bool {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      hotkeyLogger.info("Keyboard event tap received a disable notification")
      resetInput()
      refreshRegistration()
      return false
    }

    return handleInput(
      type: type,
      keyCode: UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)),
      modifiers: event.flags.hotkeyModifiers,
      isRepeat: type == .keyDown && event.getIntegerValueField(.keyboardEventAutorepeat) != 0
    )
  }

  private func startFallbackMonitors() {
    if globalFallbackMonitor == nil {
      globalFallbackMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) {
        [weak self] event in
        MainActor.assumeIsolated { _ = self?.handleFallbackEvent(event) }
      }
    }
    if localFallbackMonitor == nil {
      localFallbackMonitor = NSEvent.addLocalMonitorForEvents(
        matching: [.flagsChanged, .keyDown, .keyUp]
      ) { [weak self] event in
        let consumed = MainActor.assumeIsolated { self?.handleFallbackEvent(event) == true }
        return consumed ? nil : event
      }
    }
  }

  private func handleFallbackEvent(_ event: NSEvent) -> Bool {
    let type: CGEventType
    switch event.type {
    case .flagsChanged: type = .flagsChanged
    case .keyDown: type = .keyDown
    case .keyUp: type = .keyUp
    default: return false
    }
    return handleInput(
      type: type, keyCode: event.keyCode, modifiers: event.modifierFlags.hotkeyModifiers,
      isRepeat: event.type == .keyDown && event.isARepeat
    )
  }

  func handleInput(
    type: CGEventType, keyCode: UInt16, modifiers: [HotkeyModifier], isRepeat: Bool
  ) -> Bool {
    guard !isSuspended else { return false }
    lastInputAt = .now
    let previousPending = input.pendingModeID
    let events: [HotkeyEvent]
    let consume: Bool
    switch type {
    case .flagsChanged:
      events = input.flagsChanged(modifiers, keyCode: keyCode)
      consume = false
    case .keyDown:
      if keyCode == 53, !isRepeat, abortOnEscape(keyCode, modifiers: modifiers) {
        return true
      }
      (events, consume) = input.keyDown(keyCode, modifiers: modifiers, isRepeat: isRepeat)
    case .keyUp:
      (events, consume) = input.keyUp(keyCode)
    default:
      return false
    }
    if previousPending != input.pendingModeID { schedulePendingShortcut() }
    deliver(events)
    return consume
  }

  private func schedulePendingShortcut() {
    chordActivation?.cancel()
    chordActivation = nil
    guard input.pendingModeID != nil else { return }
    let activation = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.chordActivation = nil
      self.deliver(self.input.activatePendingShortcut())
    }
    chordActivation = activation
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(120), execute: activation)
  }

  private func abortOnEscape(_ keyCode: UInt16, modifiers: [HotkeyModifier]) -> Bool {
    let activeRun = isAbortable?() == true
    let queuedStart = queuedEvents.contains { event in
      if case .down = event { return true }
      return false
    }
    guard activeRun || queuedStart else { return false }

    input.cancel(with: keyCode, modifiers: modifiers)
    schedulePendingShortcut()
    // Drop queued starts, but retain an abort that is already waiting to be delivered.
    queuedEvents.removeAll { $0 != .cancel }
    if activeRun, queuedEvents.isEmpty { deliver([.cancel]) }
    return true
  }

  private func resetInput() {
    let events = input.reset(modifiers: CGEventSource.flagsState(.combinedSessionState).hotkeyModifiers)
    schedulePendingShortcut()
    deliver(events)
  }

  private func deliver(_ events: [HotkeyEvent]) {
    guard !events.isEmpty else { return }
    queuedEvents.append(contentsOf: events)
    guard !deliveryScheduled else { return }

    // Keep application work outside the event tap callback.
    deliveryScheduled = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.deliveryScheduled = false
      let events = self.queuedEvents
      self.queuedEvents.removeAll()
      for event in events { self.onHotkeyEvent?(event) }
    }
  }

  func stop() {
    healthTimer?.invalidate()
    healthTimer = nil
    if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
    if let sleepObserver { NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver) }
    if let resignActiveObserver { NotificationCenter.default.removeObserver(resignActiveObserver) }
    wakeObserver = nil
    sleepObserver = nil
    resignActiveObserver = nil
    removeEventTap()
    removeFallbackMonitors()
    resetInput()
  }

  private func removeEventTap() {
    if let eventTapSource {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), eventTapSource, .commonModes)
    }
    if let eventTap { CFMachPortInvalidate(eventTap) }
    eventTap = nil
    eventTapSource = nil
  }

  private func removeFallbackMonitors() {
    if let globalFallbackMonitor { NSEvent.removeMonitor(globalFallbackMonitor) }
    if let localFallbackMonitor { NSEvent.removeMonitor(localFallbackMonitor) }
    globalFallbackMonitor = nil
    localFallbackMonitor = nil
  }
}
