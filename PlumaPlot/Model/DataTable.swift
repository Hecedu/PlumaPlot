//
//  DataTable.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// Points typed into two columns, one per row.
nonisolated struct DataTable: Equatable, Sendable {
    struct Cell: Equatable, Identifiable {
        let id = UUID()
        var text = ""

        var isBlank: Bool { text.allSatisfy(\.isWhitespace) }
    }

    struct Row: Equatable, Identifiable {
        var x = Cell()
        var y = Cell()

        var id: Cell.ID { x.id }
        var isBlank: Bool { x.isBlank && y.isBlank }
    }

    static let maximumRowCount = 1000

    /// Ends with a blank row to type in, unless the table is full.
    private(set) var rows = [Row()]
    /// Whether there was more to paste than fits.
    private(set) var isCutOff = false
    var showsLine = false

    var isBlank: Bool { rows.allSatisfy(\.isBlank) }

    func contains(_ id: Cell.ID) -> Bool {
        rows.contains { $0.x.id == id || $0.y.id == id }
    }

    /// The cell below, in the same column.
    func cell(below id: Cell.ID) -> Cell.ID? {
        for (row, next) in zip(rows, rows.dropFirst()) {
            if row.x.id == id { return next.x.id }
            if row.y.id == id { return next.y.id }
        }
        return nil
    }

    /// Text with several lines or columns, as copied from a spreadsheet, fills the cells from this
    /// one on.
    mutating func setText(_ text: String, of id: Cell.ID) {
        guard let index = rows.firstIndex(where: { $0.x.id == id || $0.y.id == id }) else { return }
        let isX = rows[index].x.id == id
        isCutOff = false
        if text.contains(where: { $0 == "\t" || $0.isNewline }) {
            paste(text, at: index, isX: isX)
        } else if isX {
            rows[index].x.text = text
        } else {
            rows[index].y.text = text
        }

        while rows.count > 1, rows.suffix(2).allSatisfy(\.isBlank) { rows.removeLast() }
        if rows.last?.isBlank == false, rows.count < Self.maximumRowCount { rows.append(Row()) }
    }

    private mutating func paste(_ text: String, at start: Int, isX: Bool) {
        var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        while lines.last?.allSatisfy(\.isWhitespace) == true { lines.removeLast() }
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
            guard let first = line.first else { continue }
            if isX {
                rows[index].x.text = first
                if line.count > 1 { rows[index].y.text = line[1] }
            } else {
                rows[index].y.text = first
            }
        }
    }

    /// The points of all complete rows, and the cells that can't be read.
    func values(
        parameters: [String: Double] = [:]
    ) -> (points: [CGPoint], invalidCells: Set<Cell.ID>) {
        var points: [CGPoint] = []
        var invalidCells: Set<Cell.ID> = []
        for row in rows {
            let values = [row.x, row.y].map { cell -> Double? in
                guard !cell.isBlank else { return nil }
                let value = Self.value(of: cell.text, parameters: parameters)
                if value == nil { invalidCells.insert(cell.id) }
                return value
            }
            if let x = values[0], let y = values[1] { points.append(CGPoint(x: x, y: y)) }
        }
        return (points, invalidCells)
    }

    private static func value(of text: String, parameters: [String: Double] = [:]) -> Double? {
        let text = text.trimmingCharacters(in: .whitespaces).replacing("−", with: "-")
        // Data can have numbers like 1.5e-7, where e isn't the constant.
        let isPlain = text.utf8.allSatisfy { "0123456789.+-eE".utf8.contains($0) }
        let value = (isPlain ? Double(text) : nil)
            ?? (try? MathExpression.constant(parsing: text, parameters: parameters))
        return value.flatMap { $0.isFinite ? $0 : nil }
    }
}
