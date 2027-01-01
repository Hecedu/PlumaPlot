import Dispatch
import Testing
@testable import PlumaPlot

/// Away from the main thread, as one test waits.
nonisolated struct ConcurrentMapTests {
    @Test(arguments: [0, 1, 2, 1000])
    func resultsAreInOrder(count: Int) {
        for workers in [[1], [1, 1, 1]] {
            let squares = concurrentMap(count: count, workers: workers) { $1 * $1 * $0 }
            #expect(squares == (0..<count).map { $0 * $0 })
        }
    }

    /// Each of the two waits for the other one, which would never start on a single core.
    @Test func partsRunAtTheSameTime() {
        let hasStarted = [DispatchSemaphore(value: 0), DispatchSemaphore(value: 0)]
        let results = concurrentMap(count: 2, workers: [0, 1]) { _, index in
            hasStarted[index].signal()
            return hasStarted[1 - index].wait(timeout: .now() + 30)
        }
        #expect(results == [.success, .success])
    }
}
