//
//  DataTable.swift
//  PlumaPlot
//

import Foundation

/// Points typed into two columns, or three for the 3D graph, one per row.
nonisolated struct DataTable: Equatable, Sendable {
    struct Cell: Equatable, Identifiable, Sendable {
        let id = UUID()
        var text = ""

        var isBlank: Bool { text.isBlank }
    }

    struct Row: Equatable, Identifiable, Sendable {
        var x = Cell()
        var y = Cell()
        /// Only used with three columns.
        var z = Cell()

        var id: Cell.ID { x.id }
        var isBlank: Bool { x.isBlank && y.isBlank && z.isBlank }

        func contains(_ id: Cell.ID) -> Bool { [x.id, y.id, z.id].contains(id) }
    }

    typealias Column = WritableKeyPath<Row, Cell> & Sendable

    /// From left to right.
    let columns: [Column]

    init(dimensions: GraphDimensions = .two) {
        columns = dimensions == .two ? [\.x, \.y] : [\.x, \.y, \.z]
    }

    static let maximumRowCount = 1000

    /// Ends with a blank row to type in, unless the table is full.
    private(set) var rows = [Row()]
    /// Whether there was more to paste than fits.
    private(set) var isCutOff = false
    /// The best-fit line, or the plane with three columns.
    var showsBestFit = false

    var isBlank: Bool { rows.allSatisfy(\.isBlank) }

    // MARK: Files

    /// What is typed in each row, without the blank one at the end.
    var texts: [[String]] {
        let last = rows.lastIndex { !$0.isBlank } ?? -1
        return rows[...last].map { row in columns.map { row[keyPath: $0].text } }
    }

    init(texts: [[String]], showsBestFit: Bool, dimensions: GraphDimensions) {
        self.init(dimensions: dimensions)
        self.showsBestFit = showsBestFit
        rows = texts.prefix(Self.maximumRowCount).map { texts in
            var row = Row()
            for (column, text) in zip(columns, texts) { row[keyPath: column].text = text }
            return row
        }
        if rows.count < Self.maximumRowCount, rows.last?.isBlank != true { rows.append(Row()) }
    }

    func contains(_ id: Cell.ID) -> Bool {
        rows.contains { $0.contains(id) }
    }

    /// The first cell to type in, of the last row.
    var freeCell: Cell? {
        guard let row = rows.last else { return nil }
        let cells = columns.map { row[keyPath: $0] }
        return cells.first(where: \.isBlank) ?? cells.last
    }

    /// The cell below, in the same column.
    func cell(below id: Cell.ID) -> Cell.ID? {
        for (row, next) in zip(rows, rows.dropFirst()) {
            for column in columns where row[keyPath: column].id == id {
                return next[keyPath: column].id
            }
        }
        return nil
    }

    /// Whether text has several lines or columns, as copied from a spreadsheet.
    static func fillsSeveralCells(_ text: String) -> Bool { text.contains { $0 == "\t" || $0.isNewline } }

    /// Text for several cells fills them from this one on.
    mutating func setText(_ text: String, of id: Cell.ID) {
        guard let index = rows.firstIndex(where: { $0.contains(id) }),
              let column = columns.firstIndex(where: { rows[index][keyPath: $0].id == id })
        else { return }
        isCutOff = false
        if Self.fillsSeveralCells(text) {
            paste(text, at: index, column: column)
        } else {
            rows[index][keyPath: columns[column]].text = text
        }

        while rows.count > 1, rows.suffix(2).allSatisfy(\.isBlank) { rows.removeLast() }
        if rows.last?.isBlank == false, rows.count < Self.maximumRowCount { rows.append(Row()) }
    }

    private mutating func paste(_ text: String, at start: Int, column firstColumn: Int) {
        var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        while lines.last?.isBlank == true { lines.removeLast() }
        // Files with commas between the columns.
        let hasTabs = text.contains("\t")
        var cells = lines.map { line in
            line.split(omittingEmptySubsequences: false) { character in
                hasTabs ? character == "\t" : ",;".contains(character)
            }
            .map { $0.trimmingCharacters(in: .whitespaces) }
        }
        // The names of the columns.
        if cells.count > 1, cells[0].allSatisfy({ Self.value(of: $0) == nil }) {
            cells.removeFirst()
        }

        let space = Self.maximumRowCount - start
        isCutOff = cells.count > space
        for (offset, line) in cells.prefix(space).enumerated() {
            let index = start + offset
            if index == rows.count { rows.append(Row()) }
            for (column, text) in zip(columns[firstColumn...], line) {
                rows[index][keyPath: column].text = text
            }
        }
    }

    /// The points of all complete rows, and the cells that can't be read. With two columns, z is zero.
    func points(
        sliderValues: [String: Double] = [:]
    ) -> (points: [SpacePoint], invalidCells: Set<Cell.ID>) {
        var points: [SpacePoint] = []
        var invalidCells: Set<Cell.ID> = []
        for row in rows {
            let values = columns.map { row[keyPath: $0] }.map { cell -> Double? in
                guard !cell.isBlank else { return nil }
                let value = Self.value(of: cell.text, sliderValues: sliderValues)
                if value == nil { invalidCells.insert(cell.id) }
                return value
            }
            let numbers = values.compactMap(\.self)
            guard numbers.count == columns.count else { continue }
            points.append(SpacePoint(numbers[0], numbers[1], numbers.count > 2 ? numbers[2] : 0))
        }
        return (points, invalidCells)
    }

    private static func value(of text: String, sliderValues: [String: Double] = [:]) -> Double? {
        let text = text.trimmingCharacters(in: .whitespaces).replacing("−", with: "-")
        // Data can have numbers like 1.5e-7, where e isn't the constant.
        let isPlain = text.utf8.allSatisfy { "0123456789.+-eE".utf8.contains($0) }
        let value = (isPlain ? Double(text) : nil)
            ?? (try? MathExpression.constant(parsing: text, sliderValues: sliderValues))
        return value.flatMap { $0.isFinite ? $0 : nil }
    }
}
