import Testing
@testable import PlumaPlot

/// What the rows of the 2D graph mean, whatever kind they are of.
struct MathStatementTests {
    @Test(arguments: [
        "x = 3", "y = 3", "y = x^2", "x = y^2", "f(t) = t^2", "z = t", "speed = 3t", "cost = 5t",
        "cost(t) = 5t", "basin(t) = 3", "v1 = 2t", "x2 = 9", "y(x) = x^2", "x^2", "area = 5",
        // Only θ is an angle.
        "r = 2t", "r(t) = cos(t)", "f(θ) = cos(θ)", "w = 2θ", "cos(θ)", "speed = 3θ",
        // Not points or curves
        "(x+1)^2", "(x+1) for x < 1, (x-1)", "(x)(x+1)",
    ])
    func functionsAreRecognized(text: String) throws {
        guard case .function = try MathStatement(parsing: text) else {
            Issue.record("\(text) isn’t a function")
            return
        }
    }

    @Test(arguments: [
        // Equations
        ("2z = t", "Use only x and y, not z and t"),
        ("x^2 + t^2 = 9", "Use only x and y, not x and t"),
        ("x + y + z = 1", "Use only x and y, not x, y, and z"),
        ("3 = 5", "An equation needs a variable, like x"),
        ("x^2 =", "This function is incomplete"),
        ("= t", "This function is incomplete"),
        ("x^2 = 9 = 9", "Unexpected “=”"),
        ("z = x + y", "Use one variable, not x and y"),
        ("x^2 + y^2", "Use one variable, not x and y"),
        ("e = t", "“e” already has a meaning"),
        // Inequalities
        ("0 < x < 3", "Use only one inequality sign"),
        ("y > x = 3", "Use only one inequality sign"),
        ("x^2 + t^2 < 9", "Use only x and y, not x and t"),
        ("3 < 5", "An inequality needs a variable, like x"),
        ("y >", "This function is incomplete"),
        ("> 3", "This function is incomplete"),
        // Points and curves
        ("(1, 2, 3)", "Points have two coordinates, like (2, 3)"),
        ("(1, 2", "Missing “)”"), ("(1,", "This function is incomplete"),
        ("(1, 2) + 1", "Unexpected “+”"), ("(1/0, 2)", "A coordinate is undefined"),
        ("(x, y)", "Use one variable, not x and y"), ("c(t) = (s, 1)", "Unknown variable “s”"),
        ("(t, 1), (t, 2)", "Write each curve on its own line"),
        ("(1, 2) for 1 < 2", "Only functions can have conditions"),
        ("(t, 1) for t", "Write conditions like x < 3"),
        // Conditions
        ("x^2 for", "This function is incomplete"),
        ("x^2 for 3", "Write conditions like x < 3"),
        ("x^2 for x <", "This function is incomplete"),
        ("x^2 {x < 3", "Missing “}”"),
        ("{x < 3: x^2", "Missing “}”"),
        ("{x < 3 x^2}", "Unexpected “}”"),
        ("{x < 3", "Missing “:” after the condition"),
        ("x, x^2 for x < 3", "Only the last part can go without a condition"),
        ("x^2 for x < 3,", "This function is incomplete"),
        ("x^2 for t < 3", "Use one variable, not x and t"),
        ("y = x^2 for y < 3", "“y” can’t be defined using itself"),
        ("y > x^2 for x < 3", "Only functions can have conditions"),
        ("x^2 + y^2 = 9 for x < 3", "Only functions can have conditions"),
        ("x^2 = 9 {x > 0}", "Only functions can have conditions"),
        // Polar curves
        ("r^2 = cos(2θ)", "Write polar curves like r = 2cos(θ)"),
        ("2cos(θ) = r", "Write polar curves like r = 2cos(θ)"),
        ("r = 2cos(", "This function is incomplete"),
        ("r = rθ", "Unknown name “rθ”"),
        ("r(θ) = 2x", "Unknown variable “x”"),
        // Sliders
        ("a = 1/0", "A slider needs a number, like a = 2"),
        ("a = 2 for a > 0", "Write the range like 0 <= a <= 5"),
        ("e = 2", "“e” already has a meaning"),
    ])
    func mistakesAreExplained(text: String, message: String) {
        #expect(throws: MathExpression.ParseError(message: message)) {
            try MathStatement(parsing: text)
        }
    }
}
