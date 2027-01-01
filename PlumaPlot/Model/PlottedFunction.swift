//
//  PlottedFunction.swift
//  PlumaPlot
//

import SwiftUI

/// How a function looks on the graph.
nonisolated struct CurveStyle: Equatable, Sendable {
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
    /// Which graph it is on.
    var dimensions = GraphDimensions.two
    /// Used instead of one from the palette.
    var customColor: Color?
    /// How wide its line is, in points.
    var thickness = 2.0
    nonisolated static let thicknessRange = 1.0...10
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
    /// A letter in a frame, as for the text boxes of other apps. Lines of text would look like a grip.
    static let noteSymbol = "character.textbox"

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
    nonisolated struct Typing: Equatable, Sendable {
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
    /// The same for the 3D graph.
    private(set) var spacePoints: [SpacePoint] = []
    var hasPoints: Bool { !points.isEmpty || !spacePoints.isEmpty }
    /// The best-fit line or plane of a table, and how well it fits.
    private(set) var fitTexts: (formula: String, rSquared: String?)?
    /// The cells of the table that aren't numbers.
    private(set) var invalidCells: Set<DataTable.Cell.ID> = []
    private(set) var errorMessage: String?
    /// The letters to add sliders for, if that is all it takes to fix the error.
    private(set) var missingSliders: [String] = []
    /// The letter this defines, even if another row already has.
    private(set) var slider: SliderDefinition?

    /// The values of the letters it uses. See `updateSliderValues`.
    private(set) var sliderValues: [String: Double] = [:]
    /// Whether another row already defines the same letter.
    private var isRepeated = false

    /// Missing for a parametric curve, points or an equation.
    var expression: MathExpression? {
        guard case .function(let expression) = statement else { return nil }
        return expression
    }

    /// What it is on the 3D graph.
    var spaceStatement: SpaceStatement? {
        guard case .space(let statement) = statement else { return nil }
        return statement
    }

    /// Not areas, points and sliders, which have nothing to find. Mistakes are explained instead.
    var isSearchable: Bool {
        switch statement {
        case .inequality, .points, .slider, .space(.inequality), .space(.points): false
        // Only the line of a table can be searched.
        case nil: table == nil && !isNote
        default: true
        }
    }

    /// Whether it is a surface or a solid, whose lines are those of the surface grid.
    var isSurface: Bool {
        switch statement {
        case .space(.function), .space(.cylindrical), .space(.spherical), .space(.surface), .space(.equation),
             .space(.inequality):
            true
        default: false
        }
    }

    /// Whether its max and min can be searched in a range. Mistakes are explained instead.
    var hasExtrema: Bool {
        switch statement {
        case .function, .space(.function), nil: true
        default: false
        }
    }

    /// What a value is searched at.
    var inputNames: [String] {
        switch statement {
        case .space(.function(let function)):
            [function.inputAxes.first.name, function.inputAxes.second.name]
        case .space(.cylindrical): ["θ", "z"]
        case .space(.spherical): ["θ", "φ"]
        case .space(.curve(let curve)): [curve.inputName]
        case .space(.surface(let surface)): surface.inputNames
        default:
            dimensions == .two ? [statement?.curve?.inputName ?? inputAxis?.name ?? "x"] : ["x", "y"]
        }
    }

    /// The axis to follow its curve along. The lines of an equation in one variable run across the
    /// axis its solutions are on.
    var inputAxis: MathExpression.Axis? {
        switch statement {
        case .function(let expression): expression.inputAxis
        case .equation(let equation): equation.variableAxis.other
        case .relation: .horizontal
        case .polar, .parametric, .points, .slider, .inequality, .space, nil: nil
        }
    }

    var color: Color { customColor ?? Self.palette[colorIndex].color }

    /// Those to choose from. None without a line.
    var lineStyles: [LineStyle] {
        switch statement {
        // A solid line would include the boundary.
        case .inequality(let inequality) where inequality.sign.isStrict: [.dashed, .dotted]
        case .space(.inequality(let inequality)) where inequality.sign.isStrict: [.dashed, .dotted]
        case .points, .space(.points): []
        case nil where table != nil: []
        default: LineStyle.allCases
        }
    }

    var isBlank: Bool { table == nil && !isNote && text.isBlank }
    /// The text, or the best-fit line of a table.
    var title: String { fitTexts?.formula ?? text }

    /// Whether an ID is that of its text field, or of a cell of the table.
    func hasField(_ id: UUID?) -> Bool {
        guard let id else { return false }
        return self.id == id || table?.contains(id) == true
    }

    /// The field to type in: the text, or the first free cell of a table.
    var fieldID: UUID {
        table?.freeCell?.id ?? id
    }

    private mutating func parse() {
        statement = nil
        errorMessage = nil
        missingSliders = []
        slider = nil
        points = []
        spacePoints = []
        fitTexts = nil
        invalidCells = []
        if let table {
            read(table)
            return
        }
        guard !isBlank, !isNote else { return }
        do {
            let statement = try MathStatement(parsing: text, sliderValues: sliderValues, for: dimensions)
            if case .slider(let slider) = statement { self.slider = slider }
            if let slider, isRepeated {
                errorMessage = "“\(slider.name)” already has a slider"
            } else {
                self.statement = statement
            }
            if case .points(let list) = statement { points = list.points }
            if case .space(.points(let list)) = statement { spacePoints = list.points }
        } catch {
            errorMessage = error.message
            missingSliders = MathStatement.missingSliders(
                in: text, sliderValues: sliderValues, for: dimensions
            )
            if !missingSliders.isEmpty {
                let names = missingSliders.formatted(.list(type: .and))
                errorMessage = "No value for \(names) yet"
            }
        }
    }

    private mutating func read(_ table: DataTable) {
        let (places, invalidCells) = table.points(sliderValues: sliderValues)
        self.invalidCells = invalidCells
        if dimensions == .two {
            points = places.map { CGPoint(x: $0.x, y: $0.y) }
        } else {
            spacePoints = places
        }
        if table.isCutOff {
            errorMessage = "Tables have up to \(DataTable.maximumRowCount) rows"
        } else if !invalidCells.isEmpty {
            errorMessage = "Enter numbers, like 2 or 1/2"
        }
        guard table.showsBestFit else { return }
        if dimensions == .three {
            if let plane = PlaneFit(points: spacePoints), let function = try? SpaceFunction(plane) {
                fitTexts = (plane.text, plane.rSquaredText)
                statement = .space(.function(function))
            } else if errorMessage == nil {
                errorMessage = "A plane needs three points that aren’t on a line"
            }
        } else if let line = LineFit(points: points), let expression = try? MathExpression(line) {
            fitTexts = (line.text, line.rSquaredText)
            statement = .function(expression)
        } else if errorMessage == nil {
            errorMessage = "A line needs two points with different x values"
        }
    }

    private func uses(_ name: String) -> Bool {
        guard let table else { return text.contains(name) }
        return table.rows.contains { row in
            table.columns.contains { row[keyPath: $0].text.contains(name) }
        }
    }

    fileprivate mutating func update(sliderValues: [String: Double], isRepeated: Bool) {
        let used = sliderValues.filter { uses($0.key) }
        guard used != self.sliderValues || isRepeated != self.isRepeated else { return }
        self.sliderValues = used
        self.isRepeated = isRepeated
        parse()
    }
}

extension [PlottedFunction] {
    /// Its place in the list, counting from 1 and leaving out notes.
    func number(of id: PlottedFunction.ID) -> Int {
        1 + prefix { $0.id != id }.count { !$0.isNote }
    }

    /// An empty function to edit, or a new one if there is none.
    mutating func showBlank(for dimensions: GraphDimensions = .two) -> PlottedFunction.ID {
        if !contains(where: \.isBlank) { append(.next(after: self, for: dimensions)) }
        let index = firstIndex(where: \.isBlank)!
        self[index].isVisible = true
        return self[index].id
    }

    /// Gives all functions the values of the sliders. Of several for one letter, the first counts.
    mutating func updateSliderValues() {
        var sliderValues: [String: Double] = [:]
        var repeatedIDs: Set<PlottedFunction.ID> = []
        for function in self {
            guard let slider = function.slider else { continue }
            if sliderValues[slider.name] == nil {
                sliderValues[slider.name] = slider.value
            } else {
                repeatedIDs.insert(function.id)
            }
        }
        for index in indices {
            self[index].update(
                sliderValues: sliderValues, isRepeated: repeatedIDs.contains(self[index].id)
            )
        }
    }
}

extension PlottedFunction {
    /// Ordered so that neighboring colors stay distinguishable with color blindness.
    nonisolated static let palette: [(name: String, color: Color)] = [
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
    static func next(
        after functions: [PlottedFunction], for dimensions: GraphDimensions = .two
    ) -> PlottedFunction {
        let uses = palette.indices.map { index in
            // Sliders and notes aren't on the graph.
            functions.count {
                $0.colorIndex == index && $0.customColor == nil && $0.slider == nil && !$0.isNote
            }
        }
        return PlottedFunction(
            colorIndex: uses.firstIndex(of: uses.min()!)!, dimensions: dimensions,
            thickness: UserDefaults.app.newLineThickness
        )
    }

    static func nextNote(
        after functions: [PlottedFunction], for dimensions: GraphDimensions = .two
    ) -> PlottedFunction {
        var function = next(after: functions, for: dimensions)
        function.noteText = ""
        return function
    }

    static func nextTable(
        after functions: [PlottedFunction], for dimensions: GraphDimensions = .two
    ) -> PlottedFunction {
        var function = next(after: functions, for: dimensions)
        function.table = DataTable(dimensions: dimensions)
        return function
    }
}

private nonisolated extension Color {
    static func adaptive(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            // One made from a `Color` would be in the extended color space, also in exported files.
            return NSColor(
                srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255, alpha: 1
            )
        })
    }
}
