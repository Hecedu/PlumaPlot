//
//  TableEditor.swift
//  PlumaPlot
//

import SwiftUI

/// The cells of a table, with its best-fit line or plane below.
struct TableEditor: View {
    /// Its place in the list, counting from 1.
    let number: Int
    @Binding var function: PlottedFunction
    let table: DataTable
    @FocusState.Binding var focusedID: UUID?
    let onShowPoints: () -> Void

    private static let rowHeight = 27.0
    /// Longer tables scroll.
    private static let maximumVisibleRowCount = 8

    private var names: [String] { Array(["x", "y", "z"].prefix(table.columns.count)) }
    private var isInSpace: Bool { function.dimensions == .three }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(names, id: \.self) { name in
                        Text(name)
                            .italic()
                            .foregroundStyle(.note)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: Self.rowHeight)
                .accessibilityHidden(true)
                rows
            }
            .background { RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(0.04)) }
            .overlay {
                RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.12))
            }

            HStack {
                Toggle(isInSpace ? "Best-Fit Plane" : "Best-Fit Line", isOn: Binding {
                    table.showsBestFit
                } set: {
                    function.table?.showsBestFit = $0
                })
                .toggleStyle(.checkbox)
                .help("Draw the \(isInSpace ? "plane" : "straight line") closest to the points")
                Spacer()
                Button("Show All Points", systemImage: "viewfinder", action: onShowPoints)
                    .labelStyle(.iconOnly)
                    .smallButton()
                    .disabled(!function.hasPoints)
                    .help("Move and zoom the graph to these points")
            }
            .font(.callout)

            if let fit = function.fitTexts, let statement = function.statement {
                VStack(alignment: .leading, spacing: 4) {
                    FormulaView(statement: statement, text: fit.formula)
                        .accessibilityElement()
                        .accessibilityLabel(isInSpace ? "Best-fit plane" : "Best-fit line")
                        .accessibilityValue(fit.formula)
                    if let text = fit.rSquared {
                        Text(text)
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.note)
                            .help(
                                "How well the \(isInSpace ? "plane" : "line") fits. "
                                    + "1 means that all points are on it."
                            )
                    }
                }
                .textSelection(.enabled)
            }
        }
        // Return moves in the table, rather than to the next function.
        .submitScope()
    }

    private var rows: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(table.rows.enumerated()), id: \.element.id) { index, row in
                        VStack(spacing: 0) {
                            Divider()
                            HStack(spacing: 0) {
                                ForEach(Array(zip(names, table.columns)), id: \.0) { name, column in
                                    if name != "x" { Divider() }
                                    field(for: row[keyPath: column], name: name, index: index)
                                }
                            }
                        }
                        .frame(height: Self.rowHeight)
                    }
                }
            }
            .frame(
                height: Self.rowHeight
                    * Double(min(table.rows.count, Self.maximumVisibleRowCount))
            )
            .scrollDisabled(table.rows.count <= Self.maximumVisibleRowCount)
            .onChange(of: focusedID) {
                guard let focusedID,
                      let row = table.rows.first(where: { $0.contains(focusedID) })
                else { return }
                proxy.scrollTo(row.id)
            }
        }
    }

    private func field(for cell: DataTable.Cell, name: String, index: Int) -> some View {
        let isInvalid = function.invalidCells.contains(cell.id)
        return TextField("", text: Binding {
            cell.text
        } set: { text in
            function.table?.setText(text, of: cell.id)
            // Below what was pasted. Otherwise the field may go on showing all of it.
            if focusedID == cell.id, DataTable.fillsSeveralCells(text) {
                focusedID = function.fieldID
            }
        })
        .textFieldStyle(.plain)
        .autocorrectionDisabled()
        .multilineTextAlignment(.center)
        .font(.body.monospacedDigit())
        .focused($focusedID, equals: cell.id)
        .onSubmit { focusedID = table.cell(below: cell.id) ?? cell.id }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Red text would be hard to read, and look like any other without seeing colors.
        .overlay {
            if isInvalid {
                RoundedRectangle(cornerRadius: 4).strokeBorder(.red, lineWidth: 1.5).padding(2)
            }
        }
        .contentShape(.rect)
        .onTapGesture { focusedID = cell.id }
        .accessibilityLabel("Table \(number), row \(index + 1), \(name)")
        .accessibilityHint(isInvalid ? "Not a number" : "")
    }
}
