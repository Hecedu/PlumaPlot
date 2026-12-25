//
//  FunctionSidebar.swift
//  PlumaPlot
//

import SwiftUI

/// The editable list of functions, with a row of buttons and the math keyboard below it.
struct FunctionSidebar<Buttons: View>: View {
    @Binding var functions: [PlottedFunction]
    /// A function to start editing, set from elsewhere.
    @Binding var editRequest: PlottedFunction.ID?
    /// Something to know about a function, shown below it.
    var note: (PlottedFunction) -> String? = { _ in nil }
    /// Moves the graph to the points of a table.
    var onShowPoints: ([CGPoint]) -> Void = { _ in }
    /// Go next to the button of the math keyboard.
    @ViewBuilder let buttons: Buttons
    /// The function being edited, or the cell of a table.
    @FocusState private var focusedID: UUID?
    @State private var lastEditedID: UUID?
    @State private var isKeyboardPresented = false
    /// Pressed, but not typed yet.
    @State private var pendingKeys: [MathKey] = []
    @State private var windowReference = WindowReference()

    var body: some View {
        VStack(spacing: 0) {
            list
            Divider()
            VStack(spacing: 10) {
                if isKeyboardPresented { MathKeyboard(onKey: type) }
                HStack {
                    buttons
                    Spacer()
                    keyboardButton
                }
            }
            .padding(12)
        }
        .background { WindowReader(reference: windowReference) }
        // There is no title bar to stay clear of, and the window's buttons are over the graph.
        .ignoresSafeArea(edges: .top)
        .onChange(of: focusedID) {
            if let focusedID { lastEditedID = focusedID }
        }
        .onChange(of: editRequest, initial: true) {
            if let editRequest { startEditing(editRequest) }
            editRequest = nil
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach($functions) { $function in
                        FunctionRow(
                            number: functions.number(of: function.id),
                            function: $function,
                            note: note(function),
                            focusedID: $focusedID,
                            onAddSliders: { functions.addMissingSliders(for: function.id) },
                            onShowPoints: { onShowPoints(function.points) },
                            onColorChange: { setColor($0, of: function.id) },
                            onRemove: { remove(function.id) }
                        )
                        .onSubmit { focusRow(after: function.id) }
                        Divider()
                    }
                }
            }
            // An inset rather than an overlay, so the last function can scroll clear of the button.
            .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
                addMenu.padding(12)
            }
            .onChange(of: focusedID) {
                // A new function may be added out of view.
                guard let function = functions.first(where: { $0.hasField(focusedID) }) else {
                    return
                }
                proxy.scrollTo(function.id)
            }
        }
    }

    private var keyboardButton: some View {
        Button { isKeyboardPresented.toggle() } label: {
            GlassButtonLabel(title: "Math Keyboard", systemImage: "keyboard")
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .help(isKeyboardPresented ? "Close math keyboard" : "Type math symbols")
        .accessibilityValue(isKeyboardPresented ? "Open" : "Closed")
    }

    private var addMenu: some View {
        PopUpMenuButton(items: [
            .init(title: "Equation", systemImage: "function", action: addFunction),
            .init(title: "Table", systemImage: "tablecells") { add(.nextTable(after: functions)) },
            .init(title: "Text", systemImage: "note.text") { add(.nextNote(after: functions)) },
        ]) {
            GlassButtonLabel(title: "Add Row", systemImage: "plus")
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .help("Add an equation, a table or text")
    }

    /// Types after the click, like the keyboard would. During the click, the text field may still
    /// get its old text back for a moment, which moves the cursor to the end.
    private func type(_ key: MathKey) {
        let isTyping = !pendingKeys.isEmpty
        pendingKeys.append(key)
        if !isTyping { Task { await typePendingKeys() } }
    }

    /// Types into the active field, or else at the end of the function edited last.
    private func typePendingKeys() async {
        defer { pendingKeys = [] }
        if let editor = windowReference.activeTextEditor {
            for key in pendingKeys { key.type(into: editor) }
            return
        }
        if functions.allSatisfy(\.isNote) { addFunction() }
        let target = functions.contains { $0.hasField(lastEditedID) }
            ? lastEditedID : functions.last { !$0.isNote }?.fieldID

        // The field takes the focus a moment later.
        for _ in 0..<100 {
            focusedID = target
            try? await Task.sleep(for: .milliseconds(20))
            guard let editor = windowReference.activeTextEditor else { continue }
            // Taking the focus selects all of the text.
            editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
            for key in pendingKeys { key.type(into: editor) }
            return
        }
    }

    private func addFunction() {
        add(.next(after: functions))
    }

    private func add(_ function: PlottedFunction) {
        functions.append(function)
        startEditing(function.fieldID)
    }

    /// Waits for a new row to be there. It can't always take the focus from another field itself.
    private func startEditing(_ id: UUID) {
        Task { focusedID = id }
    }

    private func setColor(_ color: Color, of id: PlottedFunction.ID) {
        guard let index = functions.firstIndex(where: { $0.id == id }) else { return }
        functions[index].customColor = color
    }

    private func remove(_ id: PlottedFunction.ID) {
        functions.removeAll { $0.id == id }
    }

    /// Return moves down the list, adding a row at the end.
    private func focusRow(after id: PlottedFunction.ID) {
        guard let index = functions.firstIndex(where: { $0.id == id }) else { return }
        if index + 1 < functions.count {
            focusedID = functions[index + 1].fieldID
        } else if !functions[index].text.isEmpty {
            addFunction()
        }
    }
}

private struct FunctionRow: View {
    /// Its place in the list, counting from 1.
    let number: Int
    @Binding var function: PlottedFunction
    let note: String?
    @FocusState.Binding var focusedID: UUID?
    let onAddSliders: () -> Void
    let onShowPoints: () -> Void
    /// Called for as long as the color panel is open, even without the row.
    let onColorChange: (Color) -> Void
    let onRemove: () -> Void
    @State private var isStylePresented = false

    private var isEditing: Bool { focusedID == function.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: function.isNote ? .top : .firstTextBaseline, spacing: 8) {
                if function.isNote {
                    Image(systemName: "note.text")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .accessibilityHidden(true)
                } else if function.slider == nil {
                    Button {
                        function.isVisible.toggle()
                    } label: {
                        NumberBadge(
                            number: number, color: function.color, isFilled: function.isVisible
                        )
                    }
                    .overlay { SecondaryClickArea { isStylePresented = true } }
                    .popover(isPresented: $isStylePresented, arrowEdge: .bottom) {
                        CurveStyleEditor(function: $function) {
                            ColorPanel.shared.open(with: function.color, onChange: onColorChange)
                        }
                    }
                    .accessibilityAction(named: "Change color and line") {
                        isStylePresented = true
                    }
                    .help(
                        (function.isVisible ? "Hide on graph" : "Show on graph")
                            + " (right-click for color and line)"
                    )
                    .accessibilityLabel(
                        function.isVisible ? "Hide function \(number)" : "Show function \(number)"
                    )
                } else {
                    // Nothing to hide, and no color on the graph.
                    NumberBadge(number: number, color: .secondary.opacity(0.5), isFilled: false)
                        .accessibilityHidden(true)
                }

                if let noteText = function.noteText {
                    NoteEditor(text: Binding { noteText } set: { function.noteText = $0 })
                        .focused($focusedID, equals: function.id)
                } else if let table = function.table {
                    TableEditor(
                        number: number, function: $function, table: table, focusedID: $focusedID,
                        onShowPoints: onShowPoints
                    )
                } else {
                    editor
                }

                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .foregroundStyle(.secondary)
                }
                .help(function.isNote ? "Remove text" : "Remove function")
                .accessibilityLabel(function.isNote ? "Remove text" : "Remove function \(number)")
                .frame(minHeight: function.isNote ? 22 : nil)
            }
            .font(.system(.title3, design: .serif))

            if let message = function.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if !function.missingParameters.isEmpty {
                    let isOne = function.missingParameters.count == 1
                    Button(
                        isOne ? "Add Slider" : "Add Sliders", systemImage: "slider.horizontal.3",
                        action: onAddSliders
                    )
                    .buttonStyle(.bordered)
                    .help("Add a value to change with a slider")
                }
            } else if case .slider(let slider) = function.statement {
                ParameterSlider(slider: slider, text: $function.text)
            } else if let note {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.borderless)
        .padding(12)
        .onAppear {
            // A new row is ready to type in. Its field can't take focus any earlier than this.
            let isNew = function.table?.isBlank ?? (function.noteText ?? function.text).isEmpty
            if isNew { focusedID = function.fieldID }
        }
    }

    /// Text with a typeset preview while editing, and only the typeset function afterwards.
    private var editor: some View {
        VStack(alignment: .leading, spacing: 6) {
            let statement = function.statement
            let showsText = isEditing || statement == nil

            ZStack(alignment: .leadingFirstTextBaseline) {
                // Stays in place when hidden, so it can take focus from the keyboard.
                // A title would show up as placeholder text.
                TextField("", text: $function.text)
                    .accessibilityLabel("Function \(number)")
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .focused($focusedID, equals: function.id)
                    .opacity(showsText ? 1 : 0)
                    .allowsHitTesting(showsText)

                if let statement, !showsText {
                    FormulaView(statement: statement)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                        .onTapGesture { focusedID = function.id }
                        .pointerStyle(.horizontalText)
                        .accessibilityElement()
                        .accessibilityLabel("Function \(number)")
                        .accessibilityValue(function.text)
                        .accessibilityHint("Edits the function")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { focusedID = function.id }
                }
            }
            if let statement, showsText {
                FormulaView(statement: statement)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Plain text that grows with its lines.
private struct NoteEditor: View {
    @Binding var text: String

    var body: some View {
        // Unlike a text field, it starts a new line with Return.
        TextEditor(text: $text)
            .font(.body)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Text")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                        // Where the editor starts its text.
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, -5)
            .padding(.vertical, 3)
            .accessibilityLabel("Text")
    }
}

/// Changes the value in the text of a row such as `a = 2`.
private struct ParameterSlider: View {
    let slider: SliderDefinition
    @Binding var text: String
    /// Keeps the range while the text comes from the slider. The usual one depends on the value, so
    /// its ends would move while dragging.
    @State private var dragged: (text: String, range: ClosedRange<Double>)?

    private var range: ClosedRange<Double> {
        if let dragged, dragged.text == text { dragged.range } else { slider.range }
    }

    var body: some View {
        let range = range
        Slider(
            value: Binding(
                get: { slider.value },
                set: { value in
                    let newText = SliderDefinition.text(text, withValue: value, in: range)
                    dragged = (newText, range)
                    text = newText
                }
            ),
            in: range
        ) {
            Text("Value of \(slider.name)")
        } minimumValueLabel: {
            label(range.lowerBound)
        } maximumValueLabel: {
            label(range.upperBound)
        }
        .labelsHidden()
        .controlSize(.small)
        .help("To change the range, write \(slider.name) = 2 for 0 <= \(slider.name) <= 5")
    }

    private func label(_ value: Double) -> some View {
        Text(value, format: .number.precision(.fractionLength(0...2)))
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
    }
}

/// A function's number on its color. Only an outline while the function is hidden.
private struct NumberBadge: View {
    let number: Int
    let color: Color
    let isFilled: Bool
    @Environment(\.self) private var environment

    var body: some View {
        Text(number, format: .number)
            .font(.callout.weight(.semibold).monospacedDigit())
            .foregroundStyle(isFilled ? AnyShapeStyle(numberColor) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 3)
            // A circle, which only gets wider from 100 on.
            .frame(minWidth: 22, minHeight: 22)
            .background {
                if isFilled {
                    Capsule().fill(color)
                } else {
                    Capsule().strokeBorder(color, lineWidth: 1.5)
                }
            }
            .contentShape(.capsule)
    }

    /// Black or white, whichever has more contrast with the background.
    private var numberColor: Color {
        let color = color.resolve(in: environment)
        let luminance = 0.2126 * color.linearRed + 0.7152 * color.linearGreen
            + 0.0722 * color.linearBlue
        return luminance > 0.179 ? .black : .white
    }
}

#Preview {
    @Previewable @State var functions = [PlottedFunction(colorIndex: 0)]
    FunctionSidebar(functions: $functions, editRequest: .constant(nil)) {
        PanelButtons(isSearchPresented: .constant(false), isSidebarPresented: .constant(true))
    }
        .frame(width: 300, height: 400)
}
