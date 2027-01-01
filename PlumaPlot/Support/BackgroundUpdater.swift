//
//  BackgroundUpdater.swift
//  PlumaPlot
//

import Observation

/// Calculates something for each function without blocking the interface. Each function keeps its last result
/// until then.
@Observable class BackgroundUpdater<Request: Equatable & Sendable, Result: Sendable> {
    /// A result, and what it was calculated for.
    struct Found {
        let request: Request
        let result: Result
    }

    /// The latest results, which may still be for an earlier view.
    private(set) var found: [PlottedFunction.ID: Found] = [:]
    var results: [PlottedFunction.ID: Result] { found.mapValues(\.result) }

    @ObservationIgnored private var wanted: [PlottedFunction.ID: Request] = [:]
    /// The functions that something is being calculated for.
    @ObservationIgnored private var busy: Set<PlottedFunction.ID> = []
    private let calculate: @concurrent (Request) async -> Result

    init(calculate: @escaping @concurrent (Request) async -> Result) {
        self.calculate = calculate
    }

    var isUpdating: Bool { !busy.isEmpty }

    /// A result that is there already, for updaters that keep some.
    func known(by request: Request) -> Result? { nil }
    func keep(_ result: Result, of request: Request) {}

    /// Drops the results of all other functions.
    func update(to requests: [PlottedFunction.ID: Request]) {
        wanted = requests
        if found.keys.contains(where: { requests[$0] == nil }) {
            found = found.filter { requests[$0.key] != nil }
        }
        for (id, request) in requests where found[id]?.request != request {
            if let result = known(by: request) {
                found[id] = Found(request: request, result: result)
            } else if busy.insert(id).inserted {
                Task { await calculateWanted(for: id) }
            }
        }
    }

    /// Finishes each result, so there is something new to see even if the view changes faster than that.
    /// Skips the views in between.
    private func calculateWanted(for id: PlottedFunction.ID) async {
        defer { busy.remove(id) }
        while let request = wanted[id], found[id]?.request != request {
            let result = await calculate(request)
            keep(result, of: request)
            // The function may be gone.
            if wanted[id] != nil { found[id] = Found(request: request, result: result) }
        }
    }
}
