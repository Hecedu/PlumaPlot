import Foundation
import Testing
@testable import PlumaPlot

/// Shows what is inside of what: `[top|bottom]`, `^[exponent]`, `√[root]`, `([parentheses])`.
extension MathRow {
    /// Of a function.
    var text: String { text(in: .real) }

    var outline: String {
        atoms.map { atom in
            let parts = atom.parts.map(\.outline)
            return switch atom {
            case .symbol(let symbol): String(symbol)
            case .fraction: "[\(parts[0])|\(parts[1])]"
            case .exponent: "^[\(parts[0])]"
            case .root(.square, _): "√[\(parts[0])]"
            case .root(.cube, _): "∛[\(parts[0])]"
            case .fenced(.parentheses, _): "([\(parts[0])])"
            case .fenced(.overline, _): "‾[\(parts[0])]"
            case .fenced(.bars, _): "|[\(parts[0])]|"
            case .fenced(.floor, _): "⌊[\(parts[0])]⌋"
            case .fenced(.ceiling, _): "⌈[\(parts[0])]⌉"
            }
        }.joined()
    }
}

struct MathRowTests {
    @Test(arguments: [
        ("x^2/2", "[x^[2]|2]"), ("1/2x", "[1|2]x"), ("2x/3", "[2x|3]"), ("1/x^2", "[1|x^[2]]"),
        ("(x+1)/(x-1)", "[x+1|x-1]"), ("a/b/c", "[[a|b]|c]"), ("1 + x/2", "1 + [x|2]"),
        ("-x/2", "-[x|2]"), ("2*x/3", "[2*x|3]"), ("2*-x/3", "[2*-x|3]"), ("sin x/2", "[sin x|2]"),
        ("sin(x)/x", "[sin([x])|x]"), ("1/sin(x)", "[1|sin([x])]"), ("1/sin 2x cos x", "[1|sin 2x]cos x"),
        ("1/log2(x)", "[1|log2([x])]"), ("1/sin^2(x)+1", "[1|sin^[2]([x])]+1"),
        ("x^-2", "x^[-2]"), ("x^2^3", "x^[2^[3]]"), ("x^(n+1)y", "x^[n+1]y"), ("x²³", "x^[2^[3]]"),
        ("x²+1", "x^[2]+1"), ("e^sin(x)", "e^[sin([x])]"), ("e^-x^2", "e^[-x^[2]]"),
        ("sqrt(x)", "√[x]"), ("√(x+1)", "√[x+1]"), ("xsqrt (x)", "x√[x]"), ("cbrt(x)", "∛[x]"),
        ("√x", "√x"), ("sqrt x", "sqrt x"), ("1/√2x", "[1|√ 2x]"),
        ("abs(x)^2", "|[x]|^[2]"), ("floor(x)", "⌊[x]⌋"), ("ceil(x)", "⌈[x]⌉"),
        ("2pi", "2π"), ("theta", "θ"), ("speed = 2t", "speed = 2t"), ("pitch = 2t", "pitch = 2t"),
        ("asin(x)", "sin^[-1]([x])"), ("arctan x", "tan^[-1]x"), ("acsc(x)", "csc^[-1]([x])"),
        ("2 × 3 − 1", "2 * 3 - 1"), ("x <= 3", "x ≤ 3"), ("(2, 3)", "([2, 3])"),
        ("x/2 for x < 1/2", "[x|2] for x < [1|2]"), ("{x < 0: 1/x, x}", "{x < 0: [1|x], x}"),
        // Parentheses that plain text needs for a fraction aren't shown.
        ("2(1/3)", "2[1|3]"), ("2*(1/3)", "2*[1|3]"), ("2((1/3))", "2([[1|3]])"),
        ("(1/3)x", "([[1|3]])x"), ("2(x/3)^2", "2([[x|3]])^[2]"), ("sin(x/2)", "sin([[x|2]])"),
        ("log2(x/2)", "log2([[x|2]])"), ("sin -x/2", "[sin -x|2]"),
        // Incomplete
        ("", ""), ("1/", "[1|]"), ("/2", "[|2]"), ("x^", "x^[]"), ("sqrt(", "sqrt("), ("(x+1", "(x+1"),
        ("x+1)", "x+1)"), ("1/(x", "[1|](x"), ("x^()", "x^[]"), ("sqrt()", "√[]"), (")(", ")("),
    ])
    func readsPlainText(text: String, outline: String) {
        #expect(MathRow(reading: text).outline == outline)
    }

    @Test(arguments: [
        (#"\frac{1}{2}"#, "[1|2]"), (#"\frac{x+1}{\sqrt{x}}"#, "[x+1|√[x]]"), (#"\frac12x"#, "[1|2]x"),
        (#"\sqrt[3]{x}"#, "∛[x]"), (#"\sqrt[4]{x}"#, "([x])^[[1|4]]"), ("x^{2n}", "x^[2n]"),
        ("e^{-x^2}", "e^[-x^[2]]"), (#"\left(x+1\right)^2"#, "([x+1])^[2]"),
        (#"\left|x\right|"#, "|[x]|"), ("|x| + |x-1|", "|[x]| + |[x-1]|"), ("||x|-1|", "|[|[x]|-1]|"),
        (#"\sin\left(2\pi x\right)"#, "sin([2π x])"), (#"\sin^{-1}(x)"#, "sin^[-1]([x])"),
        (#"2\cdot x \le 3"#, "2* x ≤ 3"), (#"\log_{2}(x)"#, "log2([x])"), (#"\lfloor x \rfloor"#, "⌊[ x ]⌋"),
        (#"$y = x\sin x$"#, "y = x sin x"), (#"x\text{ for }x<3"#, "x for x<3"),
        (#"r = 2\cos\theta"#, "r = 2cosθ"), (#"\varrho = \cos\phi"#, "ρ = cosφ"), (#"\frac{1}{"#, "[1|]"), (#"\foo{x}"#, "foox"), ("|x", "|x"),
        ("x^2/2\n", "[x^[2]|2] "),
    ])
    func readsPastedText(text: String, outline: String) {
        #expect(MathRow(reading: text, isPasted: true).outline == outline)
    }

    /// A fraction is a factor of its own, unless the function would be left with a plain number.
    @Test(arguments: [
        (#"\sin\theta\frac{a}{b}"#, "sin([θ])[a|b]"), (#"\sin \theta \frac{a}{b}"#, "sin ([θ])[a|b]"),
        (#"2\sin^2 3x\frac{1}{2}"#, "2sin^[2]([3x])[1|2]"), (#"\ln|x|\frac{1}{2}"#, "ln([|[x]|])[1|2]"),
        (#"\sin x\cos y\frac{1}{2}"#, "sin x cos ([y])[1|2]"), (#"\sin -x\frac{1}{2}"#, "sin ([-x])[1|2]"),
        (#"\sin x\frac{1}{2}\frac{3}{4}"#, "sin ([x])[1|2][3|4]"),
        (#"\sin\frac{x}{2}"#, "sin[x|2]"), (#"\sin 2\pi\frac{x}{3}"#, "sin 2π[x|3]"),
        (#"\sin(x)\frac{1}{2}"#, "sin([x])[1|2]"), (#"\sin x+\frac{1}{2}"#, "sin x+[1|2]"),
        (#"\sin x\cdot\frac{1}{2}"#, "sin x*[1|2]"), (#"x\frac{1}{2}"#, "x[1|2]"),
        (#"\sin x\text{ for }\frac{1}{2}<x"#, "sin x for [1|2]<x"),
    ])
    func pastedFractionsEndArguments(text: String, outline: String) {
        #expect(MathRow(reading: text, isPasted: true).outline == outline)
    }

    /// Both the way it was written, and with spaces and empty groups as websites copy it.
    @Test(arguments: [
        #"\rho=2-2\sin\phi+\sin\phi\frac{\sqrt{|\cos\phi|}}{\sin\phi+1.4}"#,
        #"\rho (\theta ,\phi )=2-2\sin \phi +\sin \phi \frac{\sqrt{|{}\cos \phi |{}}}{\sin \phi +1.4}"#,
    ])
    func pastedHeartHasItsShape(text: String) throws {
        let row = MathRow(reading: text, isPasted: true, in: .space).text(in: .space)
        let heart: SphericalFunction = try content(of: spaceStatement(row)), distance = heart.compiled()
        for angle in [-1.5, -1, 0.5, 1.2] {
            let expected = 2 - 2 * sin(angle) + sin(angle) * sqrt(abs(cos(angle))) / (sin(angle) + 1.4)
            #expect(abs(distance(SpacePoint(0, angle, 0)) - expected) < 1e-12)
        }
    }

    /// Typing stays as it is.
    @Test func typedFractionsStayInArguments() {
        #expect(MathRow(reading: "sin x (1/2)").text(in: .real) == "sin x (1/2)")
    }

    @Test(arguments: [("1/", true), ("sqrt(1/())", true), ("x^2/3", false), ("1+", false), ("", false)])
    func findsEmptyParts(text: String, hasEmptyPart: Bool) {
        #expect(MathRow(reading: text).hasEmptyPart == hasEmptyPart)
    }

    /// What was written as simply as possible stays as it is.
    @Test(arguments: [
        "x^2", "2x/3", "(x+1)/(x-1)", "1/x^2", "x^(n+1)", "sqrt(x)/2", "1/sqrt(x)", "2(1/3)", "2((1/3))",
        "sin(x/2)", "sin^2(x)", "asin(x)", "xasin(x)", "log2(x)", "abs(x-1)", "1/(2x)", "x^(-1)", "(x/2)^2",
        "x/2 for x < 3, 1 otherwise", "(cos(t), sin(t)/2)", "a = 2 for 0 ≤ a ≤ 5", "1/", "x^()", "1/(x+1)^2",
        "x^(1/2)", "(1/2)/3", "speed = 3t", "r = 2cos(θ)", "1/(sin(x))",
    ])
    func keepsSimpleText(text: String) {
        #expect(MathRow(reading: text).text == (text == "1/" ? "1/()" : text))
    }

    @Test(arguments: [
        // Symbols of different parts stay apart.
        ([.exponent(MathRow([.symbol("2")])), .symbol("3")], "^2 3"),
        ([.exponent(MathRow([.symbol("a")])), .symbol("x")], "^a x"),
        ([.symbol("x"), .root(.square, MathRow([.symbol("x")]))], "x sqrt(x)"),
        ([.symbol("2"), .root(.square, MathRow([.symbol("x")]))], "2sqrt(x)"),
        ([.symbol("-"), .fraction(MathRow([.symbol("1")]), MathRow([.symbol("2")]))], "-1/2"),
        (
            [.symbol("*"), .symbol("-"), .fraction(MathRow([.symbol("1")]), MathRow([.symbol("2")]))],
            "*-(1/2)"
        ),
        ([.fraction(MathRow([.symbol("1")]), MathRow([.fenced(.parentheses, MathRow())]))], "1/(())"),
    ] as [([MathAtom], String)])
    func writesWhatItLooksLike(atoms: [MathAtom], text: String) {
        #expect(MathRow(atoms).text == text)
    }

    static let formulas = [
        "x", "1 + 2 * x", "10 - 4 - x", "12 / 2 / x", "-x^2", "2^x^2", "2^-x", "x²", "2x^2", "3(x+1)(x-1)",
        "xsin(x)", "xe^x", "esin(x)", "sin x", "sin 2x", "sin x^2", "sin x cos x", "sin x + 1", "sin(x)^2",
        "sin^2(x)", "sin^2 x", "sin -x/2", "sin x/2", "sin(x)/2x", "sin sqrt(x)", "2sin x/3cos x", "log10 x",
        "log 20x", "log20x", "log2 8x", "log2^3(x)", "2√x + 1", "x√(x)", "1/√x", "√2x/3", "1/sin 2x",
        "1/sin^2 x + 1", "1/-x", "2*-x/3", "2/-x^2/3", "x/2*3/x", "1/2x", "1/2(x+1)", "1/(2x)", "(x/2)^2",
        "2(x/2)^2", "x^(1/x)", "x^1/x", "2^sin x", "2^sin(x)x", "1/x^2^x", "x²³", "2^2x", "abs(x)^2/abs(-x)",
        "asin(x/5)", "xacos(x/5)", "atan x/2", "acsc(5x)", "tan(x)^-1", "exp(x)/x", "-x for x < 0, x^2/2 for x < 2, 1/x",
        "x/2 {x < 1/2*8}", "--x/2", "+x/-3", "3 - -x/2", "3 - 2*+x/2", "sec x/csc x", "x(x)(x)/x(x)",
        "1/1/1/x", "(1/2)(1/x)", "2(1/2)(1/x)/3", "cbrt(x)/cbrt 2x", "e^(x)/x",
        "1/xx", "1/xsin(x)", "x/pix", "2pi/x", "floor(x/2)/2", "sqrt(x)^2/3", "sin((x/2))", "sin (x/2)x",
        "1/(x)", "1/((x))", "((x+1))/2", "1/ln x x", "1/ln x ln x", "2 ^ x", "x ^2 / 3", "1/x ^2",
    ]

    private func values(_ text: String) throws -> [Double] {
        let expression = try MathExpression(parsing: text)
        return [-2.7, -1, 0.3, 1.9, 4.1].map(expression.value)
    }

    @Test(arguments: formulas) func keepsValues(text: String) throws {
        let row = MathRow(reading: text)
        let old = try values(text), new = try values(row.text)
        for (old, new) in zip(old, new) {
            #expect(old == new || old.isNaN && new.isNaN || abs(old - new) < 1e-9 * abs(old), "\(row.text)")
        }
        #expect(MathRow(reading: row.text).outline == row.outline, "\(row.text)")
    }

    /// The same for formulas put together at random.
    @Test func keepsValuesOfRandomFormulas() throws {
        var random = SeededGenerator(state: 7)
        func pick(_ choices: [String]) -> String { choices.randomElement(using: &random)! }
        func formula(_ depth: Int) -> String {
            guard depth > 0 else { return pick(["x", "2", "3.5", "π", "e", "x", "(x)", "x²"]) }
            let a = formula(depth - 1), b = formula(depth - 1)
            return switch Int.random(in: 0..<13, using: &random) {
            case 0: "\(a)+\(b)"
            case 1: "\(a) - \(b)"
            case 2: "\(a)*\(b)"
            case 3, 4: "\(a)/\(b)"
            case 5: "\(a)^\(b)"
            case 6: "(\(a))"
            case 7: "-\(a)"
            case 8: "\(pick(["sin", "ln", "sqrt", "abs", "atan", "log2", "√", "cos^2"]))(\(a))"
            case 9: "\(pick(["sin", "ln", "sqrt", "tan", "log2", "√", "cos^2"])) \(a)"
            case 10: "(\(a))(\(b))"
            case 11: "\(a)x"
            default: "(\(a))/(\(b))"
            }
        }
        var count = 0
        for _ in 0..<4000 {
            let text = formula(Int.random(in: 1...4, using: &random))
            guard let old = try? values(text) else { continue }
            count += 1
            let row = MathRow(reading: text)
            guard row.text.utf8.count <= MathExpression.maximumLength else { continue }
            let new = try values(row.text)
            let isSame = zip(old, new).allSatisfy {
                $0 == $1 || !$0.isFinite && !$1.isFinite || abs($0 - $1) <= 1e-6 * max(abs($0), abs($1), 1e-9)
            }
            #expect(isSame, "\(text) became \(row.text)")
            // Spaces after the name of a function come and go.
            let again = MathRow(reading: row.text).outline.replacing(" ", with: "")
            #expect(again == row.outline.replacing(" ", with: ""), "\(text) became \(row.text)")
        }
        #expect(count > 2000)
    }

    // MARK: Formulas of fractals

    @Test(arguments: [
        ("conj(z)^2 + c", "‾[z]^[2] + c"), ("conj(z/2)", "‾[[z|2]]"), ("cconj(z)/c", "[c‾[z]|c]"),
        ("conj z", "conj z"), ("re(z/2)", "re([[z|2]])"), ("1/re(z)", "[1|re([z])]"), ("1/im z c", "[1|im z c]"),
        ("cpi/z", "[cπ|z]"), ("casin(z)", "csin^[-1]([z])"), ("floor(z)", "floor([z])"), ("e^(iz)", "e^[iz]"),
        (#"\overline{z}^2+\frac{c}{2}"#, "‾[z]^[2]+[c|2]"), (#"\bar z"#, "‾[z]"), (#"\Re(z)"#, "Re([z])"),
    ])
    func readsFormulasOfFractals(text: String, outline: String) {
        #expect(MathRow(reading: text, isPasted: true, in: .complex).outline == outline)
    }

    /// These are letters in a function.
    @Test func onlyFractalsHaveConjugates() {
        #expect(MathRow(reading: "conj(x)").outline == "conj([x])")
        #expect(MathRow(reading: "conj(x/2)").text == "conj(x/2)")
    }

    private func complexValues(_ text: String) throws -> [Complex] {
        let program = FractalProgram(try MathSyntax(parsingComplex: text))
        let points = [Complex(re: 0.3, im: -1.2), Complex(re: -1.7, im: 0.4), Complex(re: 2.1, im: 0.9)]
        return points.map { program.value(z: $0, c: Complex(re: 0.25 - $0.im, im: 0.6)) }
    }

    @Test(arguments: FractalFormula.famous.map(\.text) + SavedFormulaEditor.examples + [
        "cz(1-z)", "Z^2+C", "2pi i z", "c sin z", "√z + ∛c", "log2(z) - log10(c)", "arctan(z)/tau", "z³ × c ÷ 2",
        "1/2", "i", "i/2", "-i", "z^(i/2)c", "conj z c", "re z/im z", "re(z)/2im(z)", "(z/c)conj(z/c)", "zre(z)",
        "re^2(z) + im²(c)", "conj(z)^conj(c)", "1/conj(z)c", "2^conj(z)c", "conj(z)conj(c)/conj(conj(z))",
        "z/(z^2+1)^2 + c", "exp(z)/c", "i(z/2)", "I Z/2", "iz/ci", "cacos(z)", "e^iz", "abs z/2 i",
    ])
    func keepsValuesOfFormulasOfFractals(text: String) throws {
        let row = MathRow(reading: text, in: .complex), written = row.text(in: .complex)
        for (old, new) in zip(try complexValues(text), try complexValues(written)) {
            let isSame = old.re == new.re && old.im == new.im
                || hypot(old.re - new.re, old.im - new.im) <= 1e-9 * hypot(old.re, old.im)
            #expect(isSame, "\(written)")
        }
        #expect(MathRow(reading: written, in: .complex).outline == row.outline, "\(written)")
    }

    @Test(arguments: ["(", "x^", "1/(", "sqrt(", "sin ", #"\frac{"#, "|", "-"])
    func survivesDeepNesting(opening: String) {
        let text = String(repeating: opening, count: 100_000)
        #expect(!MathRow(reading: text, isPasted: true).atoms.isEmpty)
        let depth = 2 * MathExpression.maximumLength / opening.utf8.count / 2
        let nested = String(repeating: opening, count: depth) + "x" + String(repeating: ")", count: depth)
        #expect(MathRow(reading: nested).text.contains("x"))
    }
}
