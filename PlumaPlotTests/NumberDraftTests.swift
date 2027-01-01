import Testing
@testable import PlumaPlot

/// Numbers as they are typed next to the fractal.
struct NumberDraftTests {
    @Test(arguments: [0.5, 1.0 / 3, -0.743643887037151, 1e-5, -2e-9, 0, 3, 1e300])
    func numbersAreReadBack(value: Double) throws {
        let text = ConstantText.text(for: value)
        let result = try ConstantText.value(of: text)
        #expect(abs(result - value) <= 1e-9 * abs(value), "\(text)")
    }

    @Test func typedNumberIsUsedOnceConfirmed() {
        var draft = NumberDraft(0.1875)
        #expect(draft.text == "0.1875")
        // Nothing was typed.
        let unchanged = draft.confirm()
        #expect(unchanged == nil)

        draft.text = "1/4"
        let number = draft.confirm()
        #expect(number == 0.25)
        #expect(draft.text == "0.25")
        #expect(draft.message == nil)
    }

    /// What was typed stays, to correct it.
    @Test(arguments: ["0.3x+", "", "1/0"])
    func wrongNumberIsExplained(text: String) {
        var draft = NumberDraft(0.1875)
        draft.text = text
        let number = draft.confirm()
        #expect(number == nil)
        #expect(draft.text == text)
        #expect(draft.message?.isEmpty == false)

        // The point was moved in the meantime.
        draft.show(0.5)
        #expect(draft.text == "0.5")
        #expect(draft.message == nil)
    }

    @Test func constantsAreRead() throws {
        #expect(try ConstantText.value(of: "1/4") == 0.25)
        #expect(throws: (any Error).self) { try ConstantText.value(of: "x") }
        #expect(throws: (any Error).self) { try ConstantText.value(of: "1/0") }
    }
}
