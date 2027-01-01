//
//  FractalRotation.swift
//  PlumaPlot
//

import SwiftUI

/// A quarter turn of the large fractal, for the menu and VoiceOver.
nonisolated enum FractalTurn: CaseIterable {
    case left, right

    var title: String { command.title }

    var systemImage: String {
        switch self {
        case .left: "rotate.left"
        case .right: "rotate.right"
        }
    }

    var command: AppCommand {
        switch self {
        case .left: .rotateLeft
        case .right: .rotateRight
        }
    }

    /// Says how far a picture is turned. Empty if it is upright.
    /// - Parameter angle: In radians and counterclockwise.
    static func description(of angle: Double) -> String {
        let degrees = Int((angle * 180 / .pi).rounded())
        switch abs(degrees) {
        case 0: return ""
        case 180: return "Rotated 180°"
        default: return "Rotated \(abs(degrees))° \(degrees > 0 ? "left" : "right")"
        }
    }
}

/// Has quarter turns catch a twist of two fingers, and let go of it after a bit more. All angles are in
/// radians and counterclockwise.
nonisolated struct TwistSnapping {
    /// How far a quarter turn holds on to a twist, and how close to one it settles.
    private static let tolerance = Double.pi / 36
    /// How far it has been twisted since a quarter turn caught it.
    private var held = 0.0

    /// Returns where a twist leads from an angle, and whether a quarter turn has just caught it, which can be
    /// felt. The angle is missing while it is held.
    mutating func twist(from start: Double, by turn: Double) -> (angle: Double?, isCaught: Bool) {
        if start == Self.quarter(nearest: start) {
            held += turn
            let rest = abs(held) - Self.tolerance
            // Any less would still count as the quarter turn, and hold on again.
            guard rest > 1e-6 else { return (nil, false) }
            defer { held = 0 }
            return (start + (held < 0 ? -rest : rest), false)
        }
        let end = start + turn, next = Self.quarter(after: start, on: turn > 0 ? .left : .right)
        // As close as this, a viewport takes it for the quarter turn too.
        let isCaught = turn > 0 ? end >= next - 1e-6 : turn < 0 && end <= next + 1e-6
        held = isCaught ? (end - next).clamped(to: -Self.tolerance...Self.tolerance) : 0
        return (isCaught ? next : end, isCaught)
    }

    /// Returns the quarter turn to settle at when the fingers are lifted, if one is close.
    mutating func end(at angle: Double) -> Double? {
        held = 0
        let quarter = Self.quarter(nearest: angle)
        return quarter != angle && abs(quarter - angle) <= Self.tolerance ? quarter : nil
    }

    private static func quarter(nearest angle: Double) -> Double { (angle / (.pi / 2)).rounded() * .pi / 2 }

    /// The next one in a direction, and not the one it is at, if any.
    static func quarter(after angle: Double, on direction: FractalTurn) -> Double {
        let quarters = angle / (.pi / 2)
        let next = switch direction {
        case .left: (quarters + 1e-6).rounded(.down) + 1
        case .right: (quarters - 1e-6).rounded(.up) - 1
        }
        return next * .pi / 2
    }
}
