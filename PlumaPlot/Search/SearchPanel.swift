//
//  SearchPanel.swift
//  PlumaPlot
//

import SwiftUI

/// Floats over the graph to pick a search and list what it found.
struct SearchPanel: View {
    @Binding var search: GraphSearch
    let functions: [PlottedFunction]
    let outcome: SearchOutcome
    let format: (Double) -> String
    /// Stands out on the graph.
    @Binding var hoveredPoint: SearchPoint?
    /// The result last centered on.
    let selectedPoint: SearchPoint?
    let onSelect: (SearchPoint) -> Void
    /// Called when a value has been entered.
    let onSubmit: () -> Void
    let onSearchRange: () -> Void
    let onAddFunction: () -> Void
    let onClose: () -> Void

    @FocusState private var isInputFocused: Bool
    @FocusState private var isRangeFocused: Bool

    var body: some View {
        let selection = search.selection(in: functions)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Search")
                    .font(.headline)
                Spacer()
                Button(action: onClose) {
                    // Larger than the symbol, so it is easy to hit.
                    Label("Close Search", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .frame(width: 24, height: 24)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
                .help("Close search (Esc)")
            }

            kinds

            if let first = selection.first {
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 8) {
                    row(search.kind == .intersection ? "Between" : "Function") {
                        functionPicker("Function", selected: first, excluded: nil) {
                            search.firstID = $0
                        }
                    }
                    if search.kind == .intersection, let second = selection.second {
                        row("And") {
                            functionPicker("Second function", selected: second, excluded: first) {
                                search.secondID = $0
                            }
                        }
                    }
                    if search.kind == .value {
                        row("At \(first.inputName) =") {
                            TextField("At", text: $search.inputText, prompt: Text("2 or pi/2"))
                                .textFieldStyle(.roundedBorder)
                                .accessibilityLabel("\(first.inputName.uppercased()) value")
                                .autocorrectionDisabled()
                                .focused($isInputFocused)
                                .onSubmit(onSubmit)
                        }
                    }
                    if search.kind.isExtremum, !first.isEquation, first.statement?.curve == nil {
                        rangeRows(isSideways: first.inputAxis == .vertical)
                    }
                }
                .labelsHidden()
            }

            results
        }
        .padding(14)
        .frame(width: 290)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .onAppear(perform: focusInput)
        .onChange(of: search.kind, focusInput)
        .onChange(of: search.usesRange) { isRangeFocused = search.usesRange }
    }

    /// Not without a function, or the field would take the focus once one is being typed.
    private func focusInput() {
        isInputFocused = search.kind == .value && !search.needsFunction(in: functions)
    }

    /// All in sight, so it is clear what can be found.
    private var kinds: some View {
        VStack(spacing: 4) {
            ForEach([[.value, .maximum, .minimum], [.yIntercept, .intersection]], id: \.self) {
                (row: [GraphSearch.Kind]) in
                HStack(spacing: 4) {
                    ForEach(row, id: \.self) { kind in
                        Button(kind.title) { search.kind = kind }
                            .buttonStyle(KindStyle(isSelected: search.kind == kind))
                            .accessibilityAddTraits(search.kind == kind ? .isSelected : [])
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Find")
    }

    @ViewBuilder private func rangeRows(isSideways: Bool) -> some View {
        row("In") {
            Picker("Search in", selection: $search.usesRange) {
                Text("Visible Part").tag(false)
                Text("Range").tag(true)
            }
            .pickerStyle(.segmented)
        }
        if search.usesRange {
            let variable = isSideways ? "y" : "x"
            row("\(variable) from") {
                HStack(alignment: .firstTextBaseline) {
                    rangeField("Start", text: $search.rangeStart, prompt: "0")
                        .focused($isRangeFocused)
                    Text("to")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    rangeField("End", text: $search.rangeEnd, prompt: "2pi")
                }
                .onSubmit(onSearchRange)
            }
            GridRow {
                Color.clear.frame(width: 0, height: 0)
                Button("Search", action: onSearchRange)
                    .disabled(search.hasRangeResults(in: functions))
                    .accessibilityLabel("Search range")
            }
        }
    }

    private func rangeField(_ title: String, text: Binding<String>, prompt: String) -> some View {
        TextField(title, text: text, prompt: Text(prompt))
            .textFieldStyle(.roundedBorder)
            .autocorrectionDisabled()
            .accessibilityLabel("\(title) of range")
    }

    private func row(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        GridRow {
            Text(title)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
                .accessibilityHidden(true)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// A menu, unless there is nothing to choose.
    @ViewBuilder private func functionPicker(
        _ title: String, selected: PlottedFunction, excluded: PlottedFunction?,
        onChange: @escaping (PlottedFunction.ID) -> Void
    ) -> some View {
        let candidates = search.candidates(in: functions)
        if candidates.count > (search.kind == .intersection ? 2 : 1) {
            Picker(title, selection: Binding { selected.id } set: { onChange($0) }) {
                ForEach(candidates.filter { $0.id != excluded?.id }, content: name)
            }
        } else {
            name(of: selected)
                .lineLimit(1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(selected.title)
        }
    }

    private func name(of function: PlottedFunction) -> some View {
        Label {
            Text(function.title)
        } icon: {
            Image(nsImage: .dot(NSColor(function.color)))
        }
        .labelStyle(.titleAndIcon)
    }

    /// Above the results, so the buttons stay in place when a page has fewer rows.
    private var summary: some View {
        let indices = outcome.indices(onPage: search.page)
        let page = indices.lowerBound / SearchOutcome.pointsPerPage
        return HStack {
            Text(
                outcome.pageCount > 1
                    ? "\(indices.lowerBound + 1)–\(indices.upperBound) of \(outcome.points.count)"
                    : "\(outcome.points.count) points"
            )
            .font(.callout.monospacedDigit())
            .foregroundStyle(.secondary)
            if outcome.pageCount > 1 {
                Spacer()
                pageButton("Previous Page", systemImage: "chevron.left", page: page - 1)
                pageButton("Next Page", systemImage: "chevron.right", page: page + 1)
            }
        }
        .buttonStyle(.borderless)
        .padding(.leading, 6)
    }

    private func pageButton(_ title: String, systemImage: String, page: Int) -> some View {
        Button { search.page = page } label: {
            // Larger than the symbol, so it is easy to hit.
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(width: 28, height: 22)
                .contentShape(.rect)
        }
        .disabled(!(0..<outcome.pageCount).contains(page))
        .help(title)
    }

    @ViewBuilder private var results: some View {
        if !outcome.points.isEmpty {
            Divider()
            if outcome.points.count > 1 { summary }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(outcome.indices(onPage: search.page), id: \.self) { index in
                        let point = outcome.points[index]
                        ResultRow(point: point, isSelected: point == selectedPoint, format: format) {
                            onSelect(point)
                        }
                        .onHover { isHovered in
                            if isHovered {
                                hoveredPoint = point
                            } else if hoveredPoint == point {
                                hoveredPoint = nil
                            }
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: 260)
            .fixedSize(horizontal: false, vertical: true)
        }
        if let message = outcome.message {
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if search.needsFunction(in: functions) {
            Button("Add Function", systemImage: "plus", action: onAddFunction)
        }
    }
}

private struct KindStyle: ButtonStyle {
    let isSelected: Bool
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1)
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity, minHeight: 26)
            .background(
                isSelected
                    ? AnyShapeStyle(.tint)
                    : AnyShapeStyle(.primary.opacity(isHovered ? 0.14 : 0.08)),
                in: .rect(cornerRadius: 7)
            )
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
    }
}

/// Click to center on the point, or copy it.
private struct ResultRow: View {
    let point: SearchPoint
    let isSelected: Bool
    let format: (Double) -> String
    let onSelect: () -> Void
    @State private var isHovered = false
    @State private var wasCopied = false

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onSelect) {
                coordinates.contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Center on this point")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            Button(action: copy) {
                Label("Copy Point", systemImage: wasCopied ? "checkmark" : "doc.on.doc")
                    .labelStyle(.iconOnly)
                    .frame(width: 24, height: 22)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .opacity(isHovered || wasCopied ? 1 : 0.35)
            .help("Copy \(point.copyText(format: format))")
            .accessibilityValue(wasCopied ? "Copied" : "")
        }
        .padding(.leading, 6)
        .background(
            isSelected
                ? AnyShapeStyle(.tint.opacity(0.25))
                : AnyShapeStyle(.primary.opacity(isHovered ? 0.08 : 0)),
            in: .rect(cornerRadius: 6)
        )
        .onHover { isHovered = $0 }
        .task(id: wasCopied) {
            guard wasCopied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            wasCopied = false
        }
    }

    private var coordinates: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 12) {
                Text("x = \(format(point.x))")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("y = \(format(point.y))")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            if let note = point.note {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(point.copyText(format: format), forType: .string)
        wasCopied = true
    }
}

private extension NSImage {
    /// Menus draw symbols in the text color, but leave other images alone.
    static func dot(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 10, height: 10), flipped: false) { bounds in
            color.setFill()
            NSBezierPath(ovalIn: bounds).fill()
            return true
        }
    }
}

#Preview {
    @Previewable @State var search = GraphSearch()
    SearchPanel(
        search: $search, functions: [],
        outcome: SearchOutcome(points: [SearchPoint(x: 1, y: 2)], message: "Message"),
        format: { $0.formatted() }, hoveredPoint: .constant(nil), selectedPoint: nil,
        onSelect: { _ in }, onSubmit: {}, onSearchRange: {}, onAddFunction: {}, onClose: {}
    )
    .padding()
}
