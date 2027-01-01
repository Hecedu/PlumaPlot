import AppKit
import Testing
@testable import PlumaPlot

struct FractalRotationTests {
    private let size = CGSize(width: 800, height: 600)
    private let pointer = CGPoint(x: 620, y: 140)
    private let degree = Double.pi / 180

    private func angle(_ explorer: FractalExplorer) -> Double { explorer.viewport(in: size).angle / degree }

    /// Twists by a number of degrees, half a degree at a time, and returns how often it was caught.
    private func twist(_ explorer: inout FractalExplorer, by degrees: Double) -> Int {
        (0..<Int(abs(degrees) * 2)).count { _ in
            explorer.twist(by: (degrees < 0 ? -0.5 : 0.5) * degree, around: pointer, in: size)
        }
    }

    /// Until it is there. It takes less than two seconds.
    private func finish(_ explorer: inout FractalExplorer) {
        for _ in 0..<200 where explorer.isGliding { explorer.advanceGlide(by: 0.01, in: size) }
        #expect(!explorer.isGliding)
    }

    // MARK: Twisting

    @Test(arguments: [1.0, -1]) func quarterTurnsHoldAndLetGo(direction: Double) {
        var explorer = FractalExplorer()
        let home = explorer.viewport(in: size)
        // As a pinch might, by accident.
        #expect(twist(&explorer, by: 5 * direction) == 0)
        #expect(explorer.viewport(in: size) == home)
        #expect(twist(&explorer, by: 30 * direction) == 0)
        #expect(abs(angle(explorer) - 30 * direction) < 1e-6)

        // 60 to get there, and 4 more that do nothing.
        #expect(twist(&explorer, by: 64 * direction) == 1)
        #expect(angle(explorer) == 90 * direction)
        // Goes on without a jump.
        #expect(twist(&explorer, by: 2 * direction) == 0)
        #expect(abs(angle(explorer) - 91 * direction) < 1e-6)
        // And back.
        #expect(twist(&explorer, by: -2 * direction) == 1)
        #expect(angle(explorer) == 90 * direction)
    }

    /// All the way around, it is caught four times.
    @Test func eachQuarterTurnIsFeltOnce() {
        var explorer = FractalExplorer()
        #expect(twist(&explorer, by: 4 * 95 + 2) == 4)
        #expect(angle(explorer) == 0)
        #expect(twist(&explorer, by: -(4 * 95 + 4)) == 4)
        #expect(angle(explorer) == 0)
    }

    @Test func fastTwistIsCaughtToo() {
        var explorer = FractalExplorer()
        _ = twist(&explorer, by: 85)
        let isCaught = explorer.twist(by: 40 * degree, around: pointer, in: size)
        #expect(isCaught)
        #expect(angle(explorer) == 90)
    }

    @Test func pointerStaysInPlace() {
        var explorer = FractalExplorer()
        let place = explorer.viewport(in: size).mathPoint(at: pointer, in: size)
        _ = twist(&explorer, by: 140)
        let point = explorer.viewport(in: size).screenPoint(x: place.x, y: place.y, in: size)
        #expect(point.distance(to: pointer) < 1e-6)
    }

    @Test(arguments: [true, false]) func settlesNearby(glides: Bool) {
        var explorer = FractalExplorer()
        _ = twist(&explorer, by: 5 + 86)
        explorer.endTwist(around: pointer, in: size, glides: glides)
        #expect(explorer.isGliding == glides)
        finish(&explorer)
        #expect(angle(explorer) == 90)
        // Further away, it stays.
        _ = twist(&explorer, by: 5 + 40)
        explorer.endTwist(around: pointer, in: size, glides: glides)
        #expect(!explorer.isGliding && abs(angle(explorer) - 130) < 1e-6)
    }

    /// Each twist starts over.
    @Test func smallTwistsDontAddUp() {
        var explorer = FractalExplorer()
        for _ in 0..<5 {
            _ = twist(&explorer, by: 4)
            explorer.endTwist(around: pointer, in: size, glides: true)
        }
        #expect(angle(explorer) == 0 && !explorer.isGliding)
    }

    /// Each set is left at its own angle, and the small picture is upright.
    @Test func setsHaveTheirOwnAngle() {
        var explorer = FractalExplorer()
        _ = twist(&explorer, by: 5 + 30)
        explorer.swap()
        #expect(angle(explorer) == 0)
        explorer.swap()
        #expect(abs(angle(explorer) - 30) < 1e-6)
        explorer.goHome(in: size)
        #expect(explorer.viewport(in: size) == explorer.home(in: size) && angle(explorer) == 0)
    }

    /// The point is still under the mouse.
    @Test func pointCanBeMovedOnATurnedPicture() {
        var explorer = FractalExplorer()
        _ = twist(&explorer, by: 5 + 70)
        let viewport = explorer.viewport(in: size)
        let isDragged = explorer.dragPoint(to: CGPoint(x: 300, y: 200), in: size)
        #expect(isDragged)
        let moved = viewport.screenPoint(of: explorer.c, in: size)
        #expect(abs(moved.x - 300) < 0.1 && abs(moved.y - 200) < 0.1)
    }

    // MARK: Commands

    private func rotate(_ explorer: inout FractalExplorer, _ turn: FractalTurn, glides: Bool = true) {
        explorer.rotate(turn, in: GraphArea(size: size), glides: glides)
    }

    @Test func commandsGoToTheNextQuarterTurn() {
        var explorer = FractalExplorer()
        rotate(&explorer, .left)
        #expect(angle(explorer) == 0)
        finish(&explorer)
        #expect(angle(explorer) == 90)
        rotate(&explorer, .right)
        finish(&explorer)
        #expect(angle(explorer) == 0)
        for (turn, expected) in [(FractalTurn.left, 90.0), (.right, 0)] {
            explorer.goHome(in: size)
            _ = twist(&explorer, by: 5 + 30)
            rotate(&explorer, turn)
            finish(&explorer)
            #expect(angle(explorer) == expected)
        }
    }

    /// Always the way of the command, also when the shorter way would be the other.
    @Test func commandsAddUp() {
        var explorer = FractalExplorer()
        for _ in 0..<3 { rotate(&explorer, .left) }
        explorer.advanceGlide(by: 0.01, in: size)
        #expect(angle(explorer) > 10)
        finish(&explorer)
        #expect(angle(explorer) == -90)
        rotate(&explorer, .left)
        finish(&explorer)
        #expect(angle(explorer) == 0)
    }

    /// It would be left in between otherwise.
    @Test func turnFinishesWhateverHappens() {
        let changes: [(inout FractalExplorer) -> Void] = [
            { $0.changeViewport(in: size) { $0.pan(by: CGSize(width: 50, height: 20)) } },
            { $0.zoom(by: 2, around: CGPoint(x: 100, y: 100), in: size, glides: true) },
            { $0.zoom(by: 2, around: CGPoint(x: 100, y: 100), in: size, glides: false) },
            { $0.swap(); $0.swap() },
            { $0.choose(.cubic); $0.choose(.mandelbrot) },
        ]
        for change in changes {
            var explorer = FractalExplorer()
            rotate(&explorer, .left)
            explorer.advanceGlide(by: 0.02, in: size)
            #expect(angle(explorer) > 10 && angle(explorer) < 80)
            change(&explorer)
            finish(&explorer)
            #expect(angle(explorer) == 90)
        }
        // Unless it goes somewhere else.
        var explorer = FractalExplorer()
        rotate(&explorer, .left)
        explorer.goHome(in: size)
        #expect(angle(explorer) == 0 && !explorer.isGliding)
    }

    @Test func fadesWithoutMotion() {
        var explorer = FractalExplorer()
        let count = explorer.jumpCount
        rotate(&explorer, .right, glides: false)
        #expect(angle(explorer) == -90 && !explorer.isGliding && explorer.jumpCount == count + 1)
    }

    @Test func angleIsReadAloud() {
        #expect(FractalTurn.description(of: 0) == "")
        #expect(FractalTurn.description(of: 30.2 * degree) == "Rotated 30° left")
        #expect(FractalTurn.description(of: -.pi / 2) == "Rotated 90° right")
        #expect(FractalTurn.description(of: .pi) == "Rotated 180°")
    }

    // MARK: Input

    /// The system has no way to make one.
    private final class TwistEvent: NSEvent {
        var degrees: Float = 0
        var twistPhase = NSEvent.Phase.changed
        override var type: NSEvent.EventType { .rotate }
        override var rotation: Float { degrees }
        override var phase: NSEvent.Phase { twistPhase }
        override var locationInWindow: NSPoint { NSPoint(x: 30, y: 40) }
    }

    @Test @MainActor func fingersAreFollowedUntilTheyAreLifted() {
        let view = GraphInput.InputView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        var calls: [String] = []
        view.input.onRotate = { calls.append("\(($0 / .pi * 180).rounded()) at \($1.x) \($1.y)") }
        view.input.onRotateEnd = { calls.append("end at \($0.x) \($0.y)") }
        for (degrees, phase) in [(0, .began), (3, .changed), (-2, .changed), (0, .ended)] as [(Float, NSEvent.Phase)] {
            let event = TwistEvent()
            (event.degrees, event.twistPhase) = (degrees, phase)
            view.rotate(with: event)
        }
        #expect(calls == ["3.0 at 30.0 60.0", "-2.0 at 30.0 60.0", "end at 30.0 60.0"])
    }
}
