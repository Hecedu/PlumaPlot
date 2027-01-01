//
//  InputSearch.swift
//  PlumaPlot
//

/// The last sample inside on the way to one outside, by halving the way between them again and again.
/// The meshers write this out, as they do it so often that it is slower with closures in debug builds.
nonisolated func lastInside<Sample>(
    from inside: Sample, to outside: Sample, steps: Int,
    middle: (Sample, Sample) -> Sample, isInside: (Sample) -> Bool
) -> Sample {
    var (inside, outside) = (inside, outside)
    for _ in 0..<steps {
        let middle = middle(inside, outside)
        if isInside(middle) { inside = middle } else { outside = middle }
    }
    return inside
}

/// Where a function is the lowest, if it only falls before that and only rises after it.
nonisolated func lowestInput(
    of function: (Double) -> Double, from start: Double, to end: Double, steps: Int
) -> Double {
    var (low, high) = (start, end)
    for _ in 0..<steps {
        let (first, second) = (low + (high - low) / 3, high - (high - low) / 3)
        if function(first) <= function(second) { high = second } else { low = first }
    }
    return (low + high) / 2
}

/// Where a function changes its sign, looking further and further away from a place on both sides. Missing if
/// it doesn't within 40 steps.
nonisolated func closestZero(of function: (Double) -> Double, to start: Double, step: Double) -> Double? {
    for index in 0..<40 {
        for side in [1.0, -1] {
            var near = start + side * Double(index) * step
            var far = near + side * step
            let isNegative = function(near) < 0
            guard isNegative != (function(far) < 0) else { continue }
            for _ in 0..<60 {
                let middle = (near + far) / 2
                if (function(middle) < 0) == isNegative { near = middle } else { far = middle }
            }
            return abs(function(near)) < abs(function(far)) ? near : far
        }
    }
    return nil
}
