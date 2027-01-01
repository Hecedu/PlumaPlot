//
//  ConcurrentMap.swift
//  PlumaPlot
//

import Foundation
import Synchronization

/// How many cores to use in the background. One is left for the interface.
nonisolated let backgroundWorkerCount = max(1, ProcessInfo.processInfo.activeProcessorCount - 1)

/// Calculates parts of something on several cores, and returns them in order. The parts should be small,
/// as each worker takes the next one when it is done.
///
/// - Parameter workers: One for each core to use. They shouldn't share any objects, such as arrays and
///   closures. All cores would wait for each other to count the references to them, at least in builds
///   without optimization.
nonisolated func concurrentMap<Worker: Sendable, Part: Sendable>(
    count: Int, workers: [Worker], _ part: @Sendable (Worker, Int) -> Part
) -> [Part] {
    guard count > 1, workers.count > 1 else { return (0..<count).map { part(workers[0], $0) } }
    return Array(unsafeUninitializedCapacity: count) { buffer, initializedCount in
        // Each part has a place of its own.
        nonisolated(unsafe) let places = buffer
        let next = Atomic(0)
        DispatchQueue.concurrentPerform(iterations: min(count, workers.count)) {
            let worker = workers[$0]
            while true {
                let index = next.wrappingAdd(1, ordering: .relaxed).oldValue
                guard index < count else { return }
                places.initializeElement(at: index, to: part(worker, index))
            }
        }
        initializedCount = count
    }
}

/// The same for many small things, with some of them in each part.
nonisolated func concurrentMap<Worker: Sendable, Part: Sendable>(
    count: Int, atOnce size: Int, workers: [Worker], _ part: @Sendable (Worker, Range<Int>) -> Part
) -> [Part] {
    concurrentMap(count: (count + size - 1) / size, workers: workers) { worker, index in
        part(worker, index * size..<min((index + 1) * size, count))
    }
}
