import Foundation

extension OnlineTranscriber {
  /// Routes segmenter output to the socket queue. Never combine audio across a commit.
  func apply(_ actions: [SpeechSegmenter.Action]) {
    for action in actions {
      guard phase == .collecting || phase == .finishing else { return }
      switch action {
      case .audio(let pcm):
        if link == .idle { connect() }
        enqueueAudio(pcm)
      case .commit:
        commitsSent += 1
        outbox.append(.commit)
      }
    }
    pump()
  }

  private func enqueueAudio(_ pcm: Data) {
    queuedAudioBytes += pcm.count
    totalAudioBytes += pcm.count
    if totalAudioBytes > Self.maxSessionAudioBytes { return fail(.sessionLimitReached) }
    if queuedAudioBytes > Self.maxQueuedAudioBytes { return fail(.backlogOverflow) }
    // Send live buffers immediately. When the handshake or a slow send creates a
    // backlog, combine adjacent buffers into at most 200 ms per queued message.
    if case .audio(let previous) = outbox.last,
      previous.count + pcm.count <= SpeechSegmenter.bytesPerSecond / 5 {
      outbox[outbox.count - 1] = .audio(previous + pcm)
    } else {
      outbox.append(.audio(pcm))
    }
  }

  func connect() {
    guard let key else { return fail(.invalidKey) }
    let socket = makeSocket(key)
    self.socket = socket
    link = .connecting
    armWatchdog(Self.handshakeTimeout)
    socket.connect()
    receiveTask = Task { [weak self] in
      while !Task.isCancelled {
        do throws(OnlineTranscriberError) {
          let text = try await socket.receive()
          guard let self else { return socket.close() }
          self.handleServerText(text)
        } catch {
          self?.receiveFailed(error)
          return
        }
      }
    }
  }

  /// Sends queued frames strictly one at a time and re-checks consent before every frame.
  func pump() {
    guard link == .ready, !isSending, let socket, !outbox.isEmpty else { return }
    guard allowed() else { return fail(.consentWithdrawn) }
    let outbound = outbox.removeFirst()
    guard let frame = RealtimeWire.frame(outbound) else { return fail(.protocolFailure) }
    isSending = true
    sendTask = Task { [weak self] in
      do throws(OnlineTranscriberError) {
        guard !Task.isCancelled, self?.socket != nil else { return }
        guard self?.allowed() == true else { throw OnlineTranscriberError.consentWithdrawn }
        try await socket.send(frame)
        self?.sendCompleted(outbound)
      } catch {
        self?.fail(error)
      }
    }
  }

  private func sendCompleted(_ outbound: Outbound) {
    guard phase == .collecting || phase == .finishing else { return }
    sendTask = nil
    if case .audio(let pcm) = outbound { queuedAudioBytes -= pcm.count }
    isSending = false
    if phase == .finishing { armWatchdog(Self.finishTimeout) }
    pump()
    completeIfDone()
  }

  func sendSessionUpdate() {
    guard let socket,
      let update = RealtimeWire.sessionUpdate(
        languageCode: languageCode, delay: requestedDelay ? "minimal" : nil)
    else {
      return fail(.protocolFailure)
    }
    guard allowed() else { return fail(.consentWithdrawn) }
    link = .configuring
    sendTask = Task { [weak self] in
      do throws(OnlineTranscriberError) {
        guard !Task.isCancelled, self?.socket != nil else { return }
        guard self?.allowed() == true else { throw OnlineTranscriberError.consentWithdrawn }
        try await socket.send(update)
      } catch {
        self?.fail(error)
      }
    }
  }

  func becomeReady() {
    link = .ready
    watchdog?.cancel()
    if phase == .finishing { armWatchdog(Self.finishTimeout) }
    guard let socket else { return }
    pingTask = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: Self.pingInterval)
        guard !Task.isCancelled else { return }
        guard let self else { return socket.close() }
        guard self.allowed() else { return self.fail(.consentWithdrawn) }
        do throws(OnlineTranscriberError) { try await socket.ping() } catch {
          return self.fail(error)
        }
      }
    }
    pump()
  }

  func receiveFailed(_ error: OnlineTranscriberError) {
    guard phase == .collecting || phase == .finishing else { return }
    fail(error)
  }

  func armWatchdog(_ duration: Duration) {
    watchdog?.cancel()
    watchdog = Task { [weak self] in
      try? await Task.sleep(for: duration)
      guard !Task.isCancelled else { return }
      self?.fail(.timedOut)
    }
  }

  func fail(_ error: OnlineTranscriberError) {
    guard phase == .collecting || phase == .finishing else { return }
    let notifyOwner = phase == .collecting
    phase = .failed(error)
    let waiter = finishWaiter
    finishWaiter = nil
    teardown()
    waiter?.resume(throwing: error)
    if notifyOwner { onFailure() }
  }

  func teardown() {
    sendTask?.cancel()
    sendTask = nil
    receiveTask?.cancel()
    pingTask?.cancel()
    watchdog?.cancel()
    receiveTask = nil
    pingTask = nil
    watchdog = nil
    socket?.close()
    socket = nil
    outbox = []
    queuedAudioBytes = 0
    isSending = false
    lastPartial = ""
    segmenter = SpeechSegmenter()
    resampler = PCM16Resampler()
    ledger.clear()
  }
}
