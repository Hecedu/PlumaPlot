//
//  PlottedFunction.swift
//  PlumaPlot
//

import SwiftUI

/// How a function looks on the graph.
struct CurveStyle: Equatable {
    var colorIndex: Int
    var customColor: Color?
    var thickness: Double
    var lineStyle: LineStyle
}

/// One row of the sidebar: what the user typed, and how it appears on the graph.
struct PlottedFunction: Identifiable {
    let id = UUID()
    /// Its place in the palette.
    var colorIndex: Int {
        didSet { customColor = nil }
    }
    /// Used instead of one from the palette.
    var customColor: Color?
    /// How wide its line is, in points.
    var thickness = 2.0
    static let thicknesses = 1.0...10
    /// One of `lineStyles`.
    var lineStyle: LineStyle {
        get { lineStyles.contains(chosenLineStyle) ? chosenLineStyle : lineStyles.first ?? .solid }
        set { chosenLineStyle = newValue }
    }
    private var chosenLineStyle = LineStyle.solid

    /// All of how it looks.
    var style: CurveStyle {
        get {
            CurveStyle(
                colorIndex: colorIndex, customColor: customColor, thickness: thickness,
                lineStyle: chosenLineStyle
            )
        }
        set {
            // Resets the custom color.
            colorIndex = newValue.colorIndex
            customColor = newValue.customColor
            thickness = newValue.thickness
            chosenLineStyle = newValue.lineStyle
        }
    }

    var isVisible = true
    var text = "" {
        didSet { parse() }
    }
    /// The points of a table, which has no text.
    var table: DataTable? {
        didSet { if table != oldValue { parse() } }
    }

    /// The words of a note, which has nothing on the graph.
    var noteText: String?
    var isNote: Bool { noteText != nil }

    /// What the menus and VoiceOver call it.
    var kind: String {
        if isNote { return "Text" }
        if table != nil { return "Table" }
        return slider == nil ? "Function" : "Slider"
    }
    /// Sliders and notes have nothing on the graph to hide or give a color.
    var isDrawable: Bool { !isNote && slider == nil }

    /// What the graph depends on, besides the sliders.
    struct Content: Equatable {
        let text: String
        let table: DataTable?
    }

    var content: Content { Content(text: text, table: table) }

    /// Everything that is typed in its row.
    struct Typing: Equatable {
        var text = ""
        var table: DataTable?
        var noteText: String?
    }

    var typing: Typing {
        get { Typing(text: text, table: table, noteText: noteText) }
        set {
            text = newValue.text
            table = newValue.table
            noteText = newValue.noteText
        }
    }

    /// The function, or the best-fit line of a table.
    private(set) var statement: MathStatement?
    /// Written as text or in a table.
    private(set) var points: [CGPoint] = []
    /// The best-fit line, if the table shows one.
    private(set) var fit: LineFit?
    /// The cells of the table that aren't numbers.
    private(set) var invalidCells: Set<DataTable.Cell.ID> = []
    private(set) var errorMessage: String?
    /// The letters to add sliders for, if that is all it takes to fix the error.
    private(set) var missingParameters: [String] = []
    /// The letter this defines, even if another row already has.
    private(set) var slider: SliderDefinition?

    /// The values of the letters it uses, from the sliders. See `updateParameters`.
    private(set) var parameters: [String: Double] = [:]
    /// Whether another row already defines the same letter.
    private var isRepeated = false

    /// Missing for a parametric curve, points or an equation.
    var expression: MathExpression? {
        guard case .function(let expression) = statement else { return nil }
        return expression
    }

    /// Not areas, points and sliders, which have nothing to find. Mistakes are explained instead.
    var isSearchable: Bool {
        switch statement {
        case .inequality, .points, .slider: false
        // Only the line of a table can be searched.
        case nil: table == nil && !isNote
        default: true
        }
    }

    /// Whether it is an equation in one or two variables, rather than a function.
    var isEquation: Bool {
        switch statement {
        case .equation, .relation: true
        default: false
        }
    }

    /// What a value is searched at.
    var inputName: String {
        statement?.curve?.inputName ?? (inputAxis == .vertical ? "y" : "x")
    }

    /// The axis to follow its curve along. The lines of an equation in one variable run across the
    /// axis its solutions are on.
    var inputAxis: MathExpression.Axis? {
        switch statement {
        case .function(let expression): expression.inputAxis
        case .equation(let equation): equation.variableAxis.other
        case .relation: .horizontal
        case .polar, .parametric, .points, .slider, .inequality, nil: nil
        }
    }

    var color: Color { customColor ?? Self.palette[colorIndex].color }

    /// Those to choose from. None without a line.
    var lineStyles: [LineStyle] {
        switch statement {
        // A solid line would include the boundary.
        case .inequality(let inequality) where inequality.isStrict: [.dashed, .dotted]
        case .points: []
        case nil where table != nil: []
        default: LineStyle.allCases
        }
    }

    var isBlank: Bool { table == nil && !isNote && text.allSatisfy(\.isWhitespace) }
    /// The text, or the best-fit line of a table.
    var title: String { fit?.text ?? text }

    /// Whether an ID is that of its text field, or of a cell of the table.
    func hasField(_ id: UUID?) -> Bool {
        guard let id else { return false }
        return self.id == id || table?.contains(id) == true
    }

    /// The field to type in: the text, or the first free cell of a table.
    var fieldID: UUID {
        guard let table, let row = table.rows.last else { return id }
        return row.x.isBlank ? row.x.id : row.y.id
    }

    private mutating func parse() {
        statement = nil
        errorMessage = nil
        missingParameters = []
        slider = nil
        points = []
        fit = nil
        invalidCells = []
        if let table {
            read(table)
            return
        }
        guard !isBlank, !isNote else { return }
        do {
            let statement = try MathStatement(parsing: text, parameters: parameters)
            if case .slider(let slider) = statement { self.slider = slider }
            if let slider, isRepeated {
                errorMessage = "“\(slider.name)” already has a slider"
            } else {
                self.statement = statement
            }
            if case .points(let list) = statement { points = list.points }
        } catch {
            errorMessage = error.message
            missingParameters = MathStatement.missingParameters(in: text, parameters: parameters)
            if !missingParameters.isEmpty {
                let names = missingParameters.formatted(.list(type: .and))
                errorMessage = "No value for \(names) yet"
            }
        }
    }

    private mutating func read(_ table: DataTable) {
        (points, invalidCells) = table.values(parameters: parameters)
        if table.isCutOff {
            errorMessage = "Tables have up to \(DataTable.maximumRowCount) rows"
        } else if !invalidCells.isEmpty {
            errorMessage = "Enter numbers, like 2 or 1/2"
        }
        guard table.showsLine else { return }
        if let line = LineFit(points: points), let expression = try? MathExpression(line) {
            fit = line
            statement = .function(expression)
        } else if errorMessage == nil {
            errorMessage = "A line needs two points with different x values"
        }
    }

    private func uses(_ name: String) -> Bool {
        guard let table else { return text.contains(name) }
        return table.rows.contains { $0.x.text.contains(name) || $0.y.text.contains(name) }
    }

    fileprivate mutating func update(parameters: [String: Double], isRepeated: Bool) {
        let used = parameters.filter { uses($0.key) }
        guard used != self.parameters || isRepeated != self.isRepeated else { return }
        self.parameters = used
        self.isRepeated = isRepeated
        parse()
    }
}

extension [PlottedFunction] {
    /// Its place in the list, counting from 1 and leaving out notes.
    func number(of id: PlottedFunction.ID) -> Int {
        1 + prefix { $0.id != id }.count { !$0.isNote }
    }

    /// Gives all functions the values of the sliders. Of several for one letter, the first counts.
    mutating func updateParameters() {
        var parameters: [String: Double] = [:]
        var repeatedIDs: Set<PlottedFunction.ID> = []
        for function in self {
            guard let slider = function.slider else { continue }
            if parameters[slider.name] == nil {
                parameters[slider.name] = slider.value
            } else {
                repeatedIDs.insert(function.id)
            }
        }
        for index in indices {
            self[index].update(
                parameters: parameters, isRepeated: repeatedIDs.contains(self[index].id)
            )
        }
    }
}

extension PlottedFunction {
    /// Ordered so that neighboring colors stay distinguishable with color blindness.
    static let palette: [(name: String, color: Color)] = [
        ("Blue", .adaptive(light: 0x257DE0, dark: 0x338CED)),
        ("Orange", .adaptive(light: 0xF47230, dark: 0xE76624)),
        ("Teal", .adaptive(light: 0x00B894, dark: 0x00A888)),
        ("Yellow", .adaptive(light: 0xF2A600, dark: 0xD28E05)),
        ("Pink", .adaptive(light: 0xEE7FAC, dark: 0xE24D8B)),
        ("Green", .adaptive(light: 0x008A17, dark: 0x0AAC23)),
        ("Purple", .adaptive(light: 0x6A4CE2, dark: 0x9887EF)),
        ("Red", .adaptive(light: 0xEC4647, dark: 0xEB6263)),
    ]

    /// A new function in the least used color, preferring earlier palette entries.
    static func next(after functions: [PlottedFunction]) -> PlottedFunction {
        let uses = palette.indices.map { index in
            // Sliders and notes aren't on the graph.
            functions.count {
                $0.colorIndex == index && $0.customColor == nil && $0.slider == nil && !$0.isNote
            }
        }
        return PlottedFunction(colorIndex: uses.firstIndex(of: uses.min()!)!)
    }

    static func nextNote(after functions: [PlottedFunction]) -> PlottedFunction {
        var function = next(after: functions)
        function.noteText = ""
        return function
    }

    static func nextTable(after functions: [PlottedFunction]) -> PlottedFunction {
        var function = next(after: functions)
        function.table = DataTable()
        return function
    }
}

private extension Color {
    static func adaptive(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
                green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}
