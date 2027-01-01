import Testing
@testable import PlumaPlot

struct MathEditorTests {
    /// `←→↑↓` move, `⌫⌦` delete, `⇥⇤` go to the next or last part, `⇐⇒` select. Everything else is typed.
    private func press(_ keys: String, in editor: inout MathEditor) {
        for key in keys {
            switch key {
            case "←": editor.move(.left)
            case "→": editor.move(.right)
            case "↑": editor.move(.up)
            case "↓": editor.move(.down)
            case "⇐": editor.move(.left, isSelecting: true)
            case "⇒": editor.move(.right, isSelecting: true)
            case "⌫": editor.delete()
            case "⌦": editor.delete(isForward: true)
            case "⇥": _ = editor.moveToPart(isForward: true)
            case "⇤": _ = editor.moveToPart(isForward: false)
            case "⌘": editor.selectAll()
            default:
                editor.type(key)
                if key.isLetter { _ = editor.convertWord() }
            }
        }
    }

    /// With `‸` where the cursor is.
    private func outline(
        afterPressing keys: String, in text: String = "", _ vocabulary: MathVocabulary = .real
    ) -> String {
        var editor = MathEditor(MathRow(reading: text, in: vocabulary), in: vocabulary)
        press(keys, in: &editor)
        editor.insert([.symbol("‸")])
        return editor.root.outline
    }

    @Test(arguments: [
        // Fractions
        ("1/2", "[1|2‸]"), ("1/2→+x", "[1|2]+x‸"), ("x+1/2", "x+[1|2‸]"), ("/1↓2", "[1|2‸]"),
        ("(x+1)/2", "[x+1|2‸]"), ("2sin(x)/3", "[2sin([x])|3‸]"), ("y=x/2", "y=[x|2‸]"),
        ("x^2→/2", "[x^[2]|2‸]"), ("1/2/3", "[1|[2|3‸]]"), ("x for x/", "x for [x|‸]"),
        ("1÷2", "[1|2‸]"), ("1/2 +3", "[1|2]+3‸"),
        // Exponents
        ("x^2", "x^[2‸]"), ("x^2→+1", "x^[2]+1‸"), ("x^2 +1", "x^[2]+1‸"), ("x^n+1", "x^[n+1‸]"),
        ("x²+1", "x^[2]+1‸"), ("x^2→^3", "x^[23‸]"), ("1/2→^2", "([[1|2]])^[2‸]"), ("x²²", "x^[2^[2]]‸"),
        ("x^2=9", "x^[2]=9‸"), ("1/x^2<3", "[1|x^[2]]<3‸"), ("x^2<=3", "x^[2]≤3‸"), ("x>=3", "x≥3‸"),
        ("(t^2,t", "([t^[2],t‸])"),
        // Brackets
        ("(x+1)x", "([x+1])x‸"), ("(x^2)x", "([x^[2]])x‸"), ("((x)", "([([x])‸])"), ("|x|+1", "|[x]|+1‸"),
        ("|x+|x||", "|[x+|[x]|]|‸"), ("(x+1←)", "([x+])‸1"), ("()x+1)", "([x+1])‸"),
        // Words
        ("sqrtx", "√[x‸]"), ("sqrt(x)+1", "√[x]+1‸"), ("sqrtx+1→+1", "√[x+1]+1‸"), ("2pix", "2πx‸"),
        ("cbrt8", "∛[8‸]"), ("abs(x)", "|[x]|‸"), ("floor(x)", "⌊[x]⌋‸"), ("ceilx", "⌈[x‸]⌉"),
        ("r=2cos(theta)", "r=2cos([θ])‸"), ("sqrt((x+1)x)", "√[([x+1])x]‸"), ("xsqrtx", "x√[x‸]"),
        // Signs
        ("2×3−1", "2*3-1‸"), ("2·x", "2*x‸"), (")", "‸"),
    ])
    func types(keys: String, expected: String) {
        #expect(outline(afterPressing: keys) == expected)
    }

    @Test(arguments: [
        ("conjz +c", "‾[z]+c‸"), ("conj(z)^2", "‾[z]^[2‸]"), ("conjz^2→→+c", "‾[z^[2]]+c‸"), ("cconjz", "c‾[z‸]"),
        ("re(z)/2", "[re([z])|2‸]"), ("absz→i", "|[z]|i‸"), ("floor(z)", "floor([z])‸"), ("2piiz", "2πiz‸"),
    ])
    func typesFormulasOfFractals(keys: String, expected: String) {
        #expect(outline(afterPressing: keys, .complex) == expected)
    }

    /// Only the 3D graph has a use for them.
    @Test(arguments: [
        ("rho=2sin(phi)", "ρ=2sin([φ])‸", "rho=2sin([phi])‸"), ("sinphi/2", "[sinφ|2‸]", "[sinphi|2‸]"),
        ("theta", "θ‸", "θ‸"),
    ])
    func typesSphericalCoordinates(keys: String, inSpace: String, inPlane: String) {
        #expect(outline(afterPressing: keys, .space) == inSpace)
        #expect(outline(afterPressing: keys) == inPlane)
    }

    @Test func conjugateIsAWordInFunctions() {
        #expect(outline(afterPressing: "conjx") == "conjx‸")
    }

    @Test(arguments: [
        // Moving
        ("x/2+1", "←←", "[x|2]‸+1"), ("x/2+1", "←←←", "[x|2‸]+1"), ("x/2+1", "←←←←←", "[x‸|2]+1"),
        ("x/2+1", "←←←←←←←", "‸[x|2]+1"), ("x/2+1", "←←←←←←←→→→→→", "[x|2]‸+1"),
        ("x/2+1", "←←↑", "[x‸|2]+1"), ("x/2+1", "←←↓", "[x|2‸]+1"), ("x/2+1", "←←↓↑", "[‸x|2]+1"),
        ("x/2+1", "↑", "‸[x|2]+1"), ("x/2+1", "↑↓", "[x|‸2]+1"), ("x/2+1", "←↓", "[x|2]+1‸"),
        ("x^2+1", "←←↑", "x^[2‸]+1"), ("x^2+1", "←←↑↓", "x^[2]‸+1"), ("x^2+1", "←←↑←↓", "x‸^[2]+1"),
        ("x^2+1", "←←↑←↓↑", "x^[‸2]+1"), ("1/(x^2)", "←←↑", "[‸1|x^[2]]"),
        ("sqrt(x)", "←", "√[x‸]"), ("sqrt(x)", "←←←", "‸√[x]"),
        ("1/2", "←⇤", "[1‸|2]"), ("1/2", "←⇤⇤", "‸[1|2]"), ("1/2", "←⇤⇥", "[1|‸2]"), ("1/2", "←⇤⇥⇥", "[1|2]‸"),
        ("1/2", "⇥", "[1|2]‸"),
        // Deleting
        ("x+1", "⌫", "x+‸"), ("x/2", "⌫", "[x|2‸]"), ("x/2", "⌫⌫", "[x|‸]"), ("x/2", "⌫⌫⌫", "x‸"),
        ("(x+1)/2", "⌫←⌫", "x+1‸2"), ("x^2", "⌫⌫⌫", "x‸"), ("x^2", "⌫⌫⌫⌫", "‸"), ("x^2", "⌫←⌫", "x‸2"),
        ("sqrt(x)", "⌫←⌫", "‸x"), ("sqrt()", "⌫", "‸"), ("(x)", "⌫⌫⌫", "‸"), ("x", "↑⌫", "‸x"),
        ("x/2", "↑⌦", "x‸2"), ("x/2", "↑←⌦", "[‸|2]"), ("x/2", "↑←⌦⌦", "‸2"), ("x/2", "↑←←⌦", "[‸x|2]"), ("x≤3", "⌫⌫", "x‸"),
        // Selecting
        ("x+1", "⇐⇐⌫", "x‸"), ("x+1", "⌘/", "[x+1|‸]"), ("x+1", "⌘^2", "([x+1])^[2‸]"), ("12", "⌘²", "12^[2]‸"),
        ("x+1", "⌘(", "([x+1])‸"), ("x+1", "⇐|", "x+|[1]|‸"), ("x+1", "⌘√", "√[x+1]‸"), ("x+1", "⌘3", "3‸"),
        ("x+1", "⌘←", "‸x+1"), ("x+1", "⌘→", "x+1‸"), ("x+1", "⇐⇐⇒⌫", "x+‸"),
        // Leaving a part selects all of it.
        ("x+y/2", "←⇐⇐⌫", "x+‸"), ("x+y/2", "↑⇒⇒⇒⌫", "x+‸"), ("(x+1)/2", "⇐/", "[[x+1|2]|‸]"),
    ])
    func keysChangeTheRow(text: String, keys: String, expected: String) {
        #expect(outline(afterPressing: keys, in: text) == expected)
    }

    @Test func wordsAndEdges() {
        var editor = MathEditor(MathRow(reading: "12x + sin(x)"))
        editor.moveByWord(isForward: false)
        #expect(editor.cursor == MathPosition(offset: 9))
        editor.moveByWord(isForward: false)
        #expect(editor.cursor == MathPosition(offset: 6))
        editor.deleteWord(isForward: true)
        #expect(editor.text == "12x + (x)")
        editor.moveToEdge(isEnd: false, isSelecting: true)
        #expect(editor.selectedRow.text == "12x + ")
        editor.selectWord(at: MathPosition(offset: 1))
        #expect(editor.selectedRow.text == "12")
        editor.moveToEdge(isEnd: true)
        editor.deleteToEdge(isEnd: false)
        #expect(editor.text.isEmpty)
    }

    /// The word comes back when only its conversion is undone.
    @Test func convertsOnlyCompleteWords() {
        var editor = MathEditor()
        for letter in "sqr" {
            editor.type(letter)
            let isConverted = editor.convertWord()
            #expect(!isConverted)
        }
        editor.type("t")
        let typed = editor
        let isConverted = editor.convertWord()
        #expect(isConverted && typed.text == "sqrt" && editor.text == "sqrt()")
    }

    @Test(arguments: [("√()", "x", "√[x]‸"), ("√()", "", "√[‸]"), ("e^()", "2x", "e^[2x]‸"), ("asin()", "", "sin^[-1]([‸])")])
    func fillsTemplates(template: String, selection: String, outline: String) {
        var editor = MathEditor(MathRow(reading: selection))
        editor.selectAll()
        editor.insertTemplate(MathRow(reading: template).atoms)
        editor.insert([.symbol("‸")])
        #expect(editor.root.outline == outline)
    }

    @Test(arguments: [
        ("x/2", "←", "denominator"), ("x/2", "←←", "2"), ("x/2", "←←←", "numerator"),
        ("x/2", "←←←←←", "Before fraction"), ("x/2", "←→", "After fraction"), ("x^2", "←", "exponent"),
        ("sqrt()", "←", "square root, empty"), ("x + 1", "←←", "space"), ("x+1", "⇐⇐", "+1 selected"),
    ])
    func describesMoves(text: String, keys: String, description: String) {
        var editor = MathEditor(MathRow(reading: text))
        press(String(keys.dropLast()), in: &editor)
        let old = editor.cursor
        press(String(keys.suffix(1)), in: &editor)
        #expect(editor.description(movedFrom: old) == description)
    }

    /// Whatever is typed, the cursor stays somewhere that exists, and the text can be read again.
    @Test func survivesRandomKeys() {
        var random = SeededGenerator(state: 3)
        let keys = Array("x2+-*/^()|=<, .³√←→↑↓⇐⇒⌫⌦⇥⇤⌘sinpiabs←→←→")
        for _ in 0..<300 {
            var editor = MathEditor()
            for _ in 0..<60 {
                press(String(keys.randomElement(using: &random)!), in: &editor)
                let cursor = editor.cursor, anchor = editor.anchor
                editor.select(from: anchor, to: cursor)
                #expect(editor.cursor == cursor && editor.anchor == anchor)
                // Goes through all places and back.
                var places: Set<MathPosition> = [], place: MathPosition? = MathPosition()
                while let current = place { places.insert(current); place = editor.position(next: current, isForward: true) }
                #expect(places.contains(cursor))
            }
            let text = editor.text
            let isComplete = (try? MathStatement(parsing: text)) != nil
            if isComplete {
                let again = MathRow(reading: text).text
                #expect(MathRow(reading: again).text == again)
                if let old = try? MathExpression(parsing: text), let new = try? MathExpression(parsing: again) {
                    let (a, b) = (old.value(at: 1.7), new.value(at: 1.7))
                    #expect(a == b || !a.isFinite && !b.isFinite || abs(a - b) <= 1e-9 * abs(a), "\(text) \(again)")
                }
            }
        }
    }
}
