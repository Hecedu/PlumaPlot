import Foundation
import Testing
@testable import PlumaPlot

/// Three rows with different heights: 0 to 40, 40 to 140, 140 to 180.
struct RowDragTests {
    private let ids = [UUID(), UUID(), UUID()]
    private var spans: [UUID: RowDrag.Span] {
        [
            ids[0]: .init(top: 0, bottom: 40), ids[1]: .init(top: 40, bottom: 140),
            ids[2]: .init(top: 140, bottom: 180),
        ]
    }

    private func gap(of row: Int, pointer: Double, scrolled: Double = 0) -> RowDrag.Gap? {
        RowDrag(id: ids[row], grabOffset: 10, pointer: pointer).gap(in: ids, spans: spans, scrolled: scrolled)
    }

    /// The middle of a row decides on which side of it another goes.
    @Test func goesToTheClosestGap() {
        #expect(gap(of: 0, pointer: 91) == .init(nextID: ids[2], height: 140))
        #expect(gap(of: 0, pointer: 161) == .init(nextID: nil, height: 180))
        #expect(gap(of: 0, pointer: 900) == .init(nextID: nil, height: 180))
        #expect(gap(of: 2, pointer: 89) == .init(nextID: ids[1], height: 40))
        #expect(gap(of: 2, pointer: -50) == .init(nextID: ids[0], height: 0))
        #expect(gap(of: 1, pointer: 19) == .init(nextID: ids[0], height: 0))
    }

    @Test func staysNextToItsOwnPlace() {
        #expect(gap(of: 0, pointer: 30) == nil && gap(of: 0, pointer: 89) == nil)
        #expect(gap(of: 1, pointer: 21) == nil && gap(of: 1, pointer: 159) == nil)
        #expect(gap(of: 2, pointer: 91) == nil && gap(of: 2, pointer: 500) == nil)
    }

    @Test func countsWhatIsScrolledAway() {
        #expect(gap(of: 0, pointer: 11, scrolled: 80) == .init(nextID: ids[2], height: 140))
    }

    /// It may be removed in the meantime, as by undoing.
    @Test func missingRowGoesNowhere() {
        let drag = RowDrag(id: UUID(), grabOffset: 0, pointer: 100)
        #expect(drag.gap(in: ids, spans: spans, scrolled: 0) == nil)
        #expect(drag.offset(in: ids, spans: spans, scrolled: 0) == 0)
    }

    @Test(arguments: [(20.0, 10.0), (-300, 0), (900, 140)])
    func rowFollowsThePointerInTheList(pointer: Double, offset: Double) {
        let drag = RowDrag(id: ids[0], grabOffset: 10, pointer: pointer)
        #expect(drag.offset(in: ids, spans: spans, scrolled: 0) == offset)
    }

    @Test func scrollsAtTheEdges() {
        func speed(_ pointer: Double) -> Double {
            RowDrag(id: ids[0], grabOffset: 0, pointer: pointer).scrollSpeed(height: 400)
        }
        #expect(speed(200) == 0 && speed(36) == 0 && speed(364) == 0)
        #expect(speed(18) == -175 && speed(382) == 175)
        #expect(speed(-900) == -700 && speed(1300) == 700)
        #expect(RowDrag(id: ids[0], grabOffset: 0, pointer: 0).scrollSpeed(height: 0) == 0)
    }
}
