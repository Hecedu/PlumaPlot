import Testing

/// Runs suites with windows one after the other. They would take the keyboard focus from each other.
struct WindowTurns: SuiteTrait, TestScoping {
    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @concurrent @Sendable () async throws -> Void
    ) async throws {
        await Turns.shared.start()
        defer { await Turns.shared.end() }
        await waitForFreeMainThread()
        try await function()
    }
}

extension Trait where Self == WindowTurns {
    static var takesTurnsWithWindows: Self { Self() }
}

private actor Turns {
    static let shared = Turns()
    private var isTaken = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func start() async {
        guard isTaken else { isTaken = true; return }
        await withCheckedContinuation { waiting.append($0) }
    }

    /// Hands over to the suite that has waited the longest.
    func end() {
        if waiting.isEmpty { isTaken = false } else { waiting.removeFirst().resume() }
    }
}

/// All tests without windows start at once, and many of them need the main thread. Windows would hardly
/// update until those are done.
@MainActor private func waitForFreeMainThread() async {
    let start = ContinuousClock.now
    var last = start, freeTurns = 0
    while freeTurns < 20, last - start < .seconds(120) {
        try? await Task.sleep(for: .milliseconds(10))
        let now = ContinuousClock.now
        freeTurns = now - last < .milliseconds(50) ? freeTurns + 1 : 0
        last = now
    }
}

/// Gives windows time to update. Other tests may keep the main thread busy for longer than that, so it
/// also waits until the main thread was free a few times.
@MainActor func updateWindows(for duration: Duration) async throws {
    let end = ContinuousClock.now + duration
    var turns = min(10, Int(duration / .milliseconds(10)))
    while turns > 0 || ContinuousClock.now < end {
        try await Task.sleep(for: .milliseconds(10))
        turns -= 1
    }
}

/// Goes on after ten seconds at the latest, for the expectation after it to fail.
@MainActor func waitUntil(_ isDone: () -> Bool) async throws {
    for _ in 0..<200 where !isDone() { try await updateWindows(for: .milliseconds(50)) }
}
