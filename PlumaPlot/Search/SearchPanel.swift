//
//  SearchPanel.swift
//  PlumaPlot
//

import SwiftUI

/// Floats over the graph to pick a search and list what it found.
struct SearchPanel: View {
    @Binding var search: GraphSearch
    var dimensions = GraphDimensions.two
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
    /// The variable of the range whose start is being typed.
    @FocusState private var focusedRange: String?

    var body: some View {
        let selection = search.selection(in: functions)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Search")
                    .font(.headline)
                Spacer()
                IconButton(
                    title: "Close Search", systemImage: "xmark", help: "Close search (Esc)",
                    width: 24, height: 24, action: onClose
                )
                .keyboardShortcut(.cancelAction)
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
                        valueRow(first.inputNames[0], text: $search.inputText, prompt: "2 or pi/2")
                            .focused($isInputFocused)
                        if first.inputNames.count > 1 {
                            valueRow(first.inputNames[1], text: $search.secondInputText, prompt: "0")
                        }
                    }
                    if search.kind.isExtremum, first.hasExtrema { rangeRows(first.inputNames) }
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
        .onChange(of: search.usesRange) {
            focusedRange = search.usesRange ? selection.first?.inputNames.first : nil
        }
        .padding(12)
        // Below the switch between the modes.
        .padding(.top, ModeSwitch.height + 8)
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
                        Button(kind.title(for: dimensions)) { search.kind = kind }
                            .buttonStyle(KindStyle(isSelected: search.kind == kind))
                            .accessibilityAddTraits(search.kind == kind ? .isSelected : [])
                    }
                }
            }
        }
        .accessibilityGroup("Find")
    }

    private func valueRow(_ name: String, text: Binding<String>, prompt: String) -> some View {
        row("At \(name) =") {
            TextField("At", text: text, prompt: Text(prompt))
                .borderedField(label: "\(name.uppercased()) value")
                .autocorrectionDisabled()
                .onSubmit(onSubmit)
        }
    }

    /// - Parameter names: Of the variables, one or two.
    @ViewBuilder private func rangeRows(_ names: [String]) -> some View {
        row("In") {
            Picker("Search in", selection: $search.usesRange) {
                Text("Visible Part").tag(false)
                Text("Range").tag(true)
            }
            .segmentedPicker()
        }
        if search.usesRange {
            rangeRow(names[0], range: $search.range)
            if names.count > 1 { rangeRow(names[1], range: $search.secondRange) }
            GridRow {
                Color.clear.frame(width: 0, height: 0)
                Button("Search", action: onSearchRange)
                    .disabled(search.rangeOutcome(in: functions) != nil)
                    .accessibilityLabel("Search range")
            }
        }
    }

    private func rangeRow(_ name: String, range: Binding<TypedRange>) -> some View {
        row("\(name) from") {
            HStack(alignment: .firstTextBaseline) {
                rangeField(dimensions == .two ? "Start" : "\(name) start", text: range.start, prompt: "0")
                    .focused($focusedRange, equals: name)
                Text("to")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                rangeField(dimensions == .two ? "End" : "\(name) end", text: range.end, prompt: "2pi")
            }
            .onSubmit(onSearchRange)
        }
    }

    private func rangeField(_ title: String, text: Binding<String>, prompt: String) -> some View {
        TextField(title, text: text, prompt: Text(prompt))
            .borderedField(label: "\(title) of range")
            .autocorrectionDisabled()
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
        .padding(.leading, 6)
    }

    private func pageButton(_ title: String, systemImage: String, page: Int) -> some View {
        IconButton(title: title, systemImage: systemImage, help: title, height: 22) { search.page = page }
            .disabled(!(0..<outcome.pageCount).contains(page))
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
            Text(message).formNote(in: .secondary)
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

            IconButton(
                title: "Copy Point", systemImage: wasCopied ? "checkmark" : "doc.on.doc",
                help: "Copy \(point.copyText(format: format))", width: 24, height: 22, action: copy
            )
            .opacity(isHovered || wasCopied ? 1 : 0.35)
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
            Group {
                if let z = point.z {
                    // Together, so that they are all as large.
                    Text("x = \(format(point.x))  y = \(format(point.y))  z = \(format(z))")
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 12) {
                        Text("x = \(format(point.x))")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("y = \(format(point.y))")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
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
}
