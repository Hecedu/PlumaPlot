import AppKit
import Testing
@testable import PlumaPlot

struct MathKeyTests {
    func key(_ label: String) throws -> MathKey {
        try #require(MathKey.rows.joined().first { $0.label == label })
    }

    /// Types into text where `[` and `]` mark the selection, and `|` the cursor.
    func typing(_ label: String, into marked: String) throws -> String {
        let editor = NSTextView()
        let parts = marked.split(separator: /[\[\]|]/, omittingEmptySubsequences: false)
        editor.string = parts.joined()
        editor.setSelectedRange(NSRange(
            location: parts[0].utf16.count, length: parts.count == 3 ? parts[1].utf16.count : 0
        ))
        try key(label).type(into: editor)

        let selection = editor.selectedRange()
        #expect(selection.length == 0)
        return (editor.string as NSString).replacingCharacters(in: selection, with: "|")
    }

    @Test(arguments: [
        ("π", "2|x", "2π|x"),
        ("π", "2[y]x", "2π|x"),
        ("( )", "2|", "2(|)"),
        ("√", "1+|", "1+√(|)"),
        ("|x|", "|", "abs(|)"),
        ("sin⁻¹", "|", "asin(|)"),
        ("x²", "x|+1", "x²|+1"),
        ("xⁿ", "x|", "x^(|)"),
        ("eˣ", "2|", "2e^(|)"),
        // With text selected
        ("√", "1+[x+2]", "1+√(x+2)|"),
        ("eˣ", "[2x]", "e^(2x)|"),
        ("x²", "[x]", "x²|"),
        ("x²", "[12]+x", "12²|+x"),
        ("x²", "[x+1]/2", "(x+1)²|/2"),
        ("x³", "[2x]", "(2x)³|"),
        ("xⁿ", "[x+1]", "(x+1)^(|)"),
        ("x²", "[(x+1)]", "(x+1)²|"),
        ("x²", "[(x)(y)]", "((x)(y))²|"),
        // Deleting
        ("⌫", "x²|+1", "x|+1"),
        ("⌫", "1[+x]", "1|"),
        ("⌫", "|x", "|x"),
        // Wider than one UTF-16 unit
        ("√", "𝑥+|", "𝑥+√(|)"),
        ("x²", "[𝑥]", "𝑥²|"),
    ])
    func types(label: String, text: String, expected: String) throws {
        #expect(try typing(label, into: text) == expected)
    }

    /// Fills in what is left to type, and checks that the app reads it.
    @Test(arguments: MathKey.rows.joined().filter { $0.edit(selection: "") != nil })
    func isReadable(key: MathKey) throws {
        let needsBase = ["x²", "x³", "xⁿ", "×", "÷"].contains(key.label)
        let edit = try #require(key.edit(selection: ""))
        var text = edit.text
        if text.hasSuffix(")") { text.insert("2", at: text.index(before: text.endIndex)) }
        if key.label == "×" || key.label == "÷" { text += "2" }
        #expect(throws: Never.self) { try MathExpression(parsing: (needsBase ? "3" : "") + text) }
    }

    @Test func labelsAreUnique() {
        let keys = MathKey.rows.joined()
        #expect(Set(keys.map(\.label)).count == keys.count)
        #expect(Set(keys.map(\.name)).count == keys.count)
    }
}
