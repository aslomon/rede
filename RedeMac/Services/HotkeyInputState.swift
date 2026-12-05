enum HotkeyEvent: Equatable {
  case down(ModeConfig.ID)
  case up(ModeConfig.ID)
  case cancel
}

struct HotkeyInputState {
  var configs: [ModeConfig.ID: HotkeyConfig]
  private(set) var pendingModeID: ModeConfig.ID?
  private var activeModeID: ModeConfig.ID?
  private var modifiers: Set<HotkeyModifier> = []
  private var pressedKeys: Set<UInt16> = []
  private var suppressedKeys: Set<UInt16> = []

  init(configs: [ModeConfig.ID: HotkeyConfig] = [:]) {
    self.configs = configs
  }

  mutating func flagsChanged(_ flags: [HotkeyModifier], keyCode: UInt16) -> [HotkeyEvent] {
    let previousModifiers = modifiers
    modifiers = Set(flags)
    if let modeID = activeModeID {
      guard !requiredModifiers(for: modeID).isSubset(of: modifiers) else { return [] }
      return releaseActiveShortcut()
    }

    let addedModifiers = modifiers.subtracting(previousModifiers)
    if addedModifiers.isEmpty {
      guard let pendingModeID, !requiredModifiers(for: pendingModeID).isSubset(of: modifiers) else {
        return []
      }
      self.pendingModeID = nil
      return [.down(pendingModeID), .up(pendingModeID)]
    }

    // An ordinary shortcut must not start when Caps Lock alone changes.
    let modeID = matchingModeID()
    let config = modeID.flatMap { configs[$0] }
    if keyCode == HotkeyKey.capsLockKeyCode, config?.modifiers.contains(.capsLock) != true {
      return []
    }
    pendingModeID = nil
    guard let modeID, let config else { return [] }
    if pressedKeys.isEmpty, HotkeyRegistry.hasLongerShortcut(than: config, in: configs) {
      pendingModeID = modeID
      return []
    }
    return activate(modeID)
  }

  mutating func keyDown(_ keyCode: UInt16, modifiers: [HotkeyModifier], isRepeat: Bool)
    -> (events: [HotkeyEvent], consume: Bool)
  {
    guard !isRepeat else { return ([], suppressedKeys.contains(keyCode)) }
    // A non-repeat down proves the previous physical press has already ended.
    var events = pressedKeys.contains(keyCode) ? keyUp(keyCode).events : []
    suppressedKeys.remove(keyCode)
    self.modifiers = Set(modifiers)
    pressedKeys.insert(keyCode)
    pendingModeID = nil

    if let modeID = activeModeID {
      if requiredModifiers(for: modeID).isSubset(of: self.modifiers) {
        return (events, false)
      }
      events += releaseActiveShortcut()
    }

    if let modeID = matchingModeID() {
      suppressedKeys.insert(keyCode)
      return (events + activate(modeID), true)
    }

    let consume = HotkeyRegistry.hasPotentialMatch(
      modifiers: modifiers, keyCodes: Array(pressedKeys), configs: configs
    )
    if consume { suppressedKeys.insert(keyCode) }
    return (events, consume)
  }

  mutating func keyUp(_ keyCode: UInt16) -> (events: [HotkeyEvent], consume: Bool) {
    let consume = suppressedKeys.remove(keyCode) != nil
    pressedKeys.remove(keyCode)
    guard let modeID = activeModeID, configs[modeID]?.keys.contains(where: {
      $0.keyCode == keyCode
    }) == true else { return ([], consume) }
    return (releaseActiveShortcut(), consume)
  }

  mutating func activatePendingShortcut() -> [HotkeyEvent] {
    guard let pendingModeID else { return [] }
    self.pendingModeID = nil
    return activate(pendingModeID)
  }

  var hasTrackedInput: Bool {
    !pressedKeys.isEmpty || !modifiers.isEmpty
  }

  /// A snapshot can retire a missing release, but only an input event can start a shortcut.
  mutating func reconcileReleasedKeys(modifiers current: [HotkeyModifier], isKeyDown: (UInt16) -> Bool)
    -> [HotkeyEvent]
  {
    modifiers.formIntersection(current)
    pressedKeys = pressedKeys.filter(isKeyDown)
    if let pendingModeID, !requiredModifiers(for: pendingModeID).isSubset(of: modifiers) {
      self.pendingModeID = nil
    }
    guard let activeModeID, let config = configs[activeModeID] else { return [] }
    if requiredModifiers(for: activeModeID).isSubset(of: modifiers),
      config.keys.allSatisfy({ pressedKeys.contains($0.keyCode) }) { return [] }
    return releaseActiveShortcut()
  }

  /// Abort the logical shortcut while retaining ownership of consumed physical presses.
  mutating func cancel(with keyCode: UInt16, modifiers: [HotkeyModifier]) {
    _ = reset(modifiers: modifiers, preserveSuppressedKeys: true)
    suppressedKeys.insert(keyCode)
  }

  mutating func reset(modifiers: [HotkeyModifier] = [], preserveSuppressedKeys: Bool = false)
    -> [HotkeyEvent]
  {
    self.modifiers = Set(modifiers)
    pendingModeID = nil
    pressedKeys.removeAll()
    if !preserveSuppressedKeys { suppressedKeys.removeAll() }
    return releaseActiveShortcut()
  }

  private func requiredModifiers(for modeID: ModeConfig.ID) -> Set<HotkeyModifier> {
    Set(configs[modeID]?.modifiers ?? [])
  }

  private func matchingModeID() -> ModeConfig.ID? {
    HotkeyRegistry.matchingModeID(
      modifiers: Array(modifiers), keyCodes: Array(pressedKeys), configs: configs
    )
  }

  private mutating func activate(_ modeID: ModeConfig.ID) -> [HotkeyEvent] {
    activeModeID = modeID
    return [.down(modeID)]
  }

  private mutating func releaseActiveShortcut() -> [HotkeyEvent] {
    guard let activeModeID else { return [] }
    self.activeModeID = nil
    return [.up(activeModeID)]
  }
}
