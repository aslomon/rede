/// Runs `body` once on the main actor after `delay`, unless cancelled.
@MainActor
func scheduleOnMain(after delay: Duration, _ body: @escaping @MainActor () -> Void) -> Task<
  Void, Never
> {
  Task { @MainActor in
    do { try await Task.sleep(for: delay) } catch { return }
    body()
  }
}

/// Repeats `tick(count)` on the main actor after `initial`, spacing ticks by `interval(count)`.
@MainActor
func repeatOnMain(
  after initial: Duration, interval: @escaping @MainActor (Int) -> Duration,
  _ tick: @escaping @MainActor (Int) -> Void
) -> Task<Void, Never> {
  Task { @MainActor in
    do { try await Task.sleep(for: initial) } catch { return }
    var count = 0
    while !Task.isCancelled {
      tick(count)
      count += 1
      do { try await Task.sleep(for: interval(count)) } catch { return }
    }
  }
}
