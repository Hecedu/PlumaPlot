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
    /// Brings the sidebar into view, as something in it was undone or redone.
    var onReveal: () -> Void = {}
    /// Go next to the button of the math keyboard.
    @ViewBuilder let buttons: Buttons
    /// The function being edited, or the cell of a table.
    @FocusState private var focusedID: UUID?
    @State private var lastEditedID: UUID?
    /// The function whose color and line are being chosen.
    @State private var styledID: PlottedFunction.ID?
    /// A row to scroll to, as it came back or moved.
    @State private var revealedID: PlottedFunction.ID?
    /// The row being edited as it was before, as its text field forgets what to undo when it is left.
    @State private var unedited: (id: PlottedFunction.ID, typing: PlottedFunction.Typing)?
    @State private var isKeyboardPresented = false
    /// Pressed, but not typed yet.
    @State private var pendingKeys: [MathKey] = []
    @State private var windowReference = WindowReference()
    @State private var scrollerStyle = NSScroller.preferredScrollerStyle
    @Environment(\.isEnabled) private var isEnabled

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
        // Changes in System Settings, or when a mouse is connected.
        .onReceive(NotificationCenter.default.publisher(
            for: NSScroller.preferredScrollerStyleDidChangeNotification
        )) { _ in scrollerStyle = NSScroller.preferredScrollerStyle }
        // There is no title bar to stay clear of, and the window's buttons are over the graph.
        .ignoresSafeArea(edges: .top)
        .onChange(of: focusedID) {
            if let focusedID { lastEditedID = focusedID }
            registerTyping()
        }
        .focusedSceneValue(\.sidebarCommands, isEnabled ? commands : nil)
        .onChange(of: editRequest, initial: true) {
            if let editRequest { startEditing(editRequest) }
            editRequest = nil
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if #available(macOS 27, *) {
                        rows.reorderable()
                    } else {
                        rows
                    }
                }
                // Without rows, it would only be as wide as the button.
                .frame(maxWidth: .infinity)
                .modifier(ReorderContainer { perform(.move($0, before: $1), named: "Move Row") })
            }
            .overlay {
                if functions.isEmpty {
                    ContentUnavailableView(
                        "No Functions", systemImage: "function",
                        description: Text("Click + to add an equation, a table or text.")
                            .foregroundStyle(.note)
                    )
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
            .onChange(of: revealedID) {
                guard let id = revealedID else { return }
                revealedID = nil
                proxy.scrollTo(id)
            }
        }
    }

    /// The space after a row. A scroll bar that only shows while scrolling goes over the rows, so the
    /// x and its clickable area stay clear of it. One that always shows has a place of its own.
    private var trailingMargin: Double {
        guard scrollerStyle == .overlay else { return 12 }
        return NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay)
            + SmallButtonStyle.overhang
    }

    private var rows: some DynamicViewContent {
        ForEach($functions) { $function in
            VStack(spacing: 0) {
                FunctionRow(
                    number: functions.number(of: function.id),
                    function: $function,
                    state: state(of: function.id),
                    note: note(function),
                    trailingMargin: trailingMargin,
                    focusedID: $focusedID,
                    isStylePresented: Binding {
                        styledID == function.id
                    } set: { isPresented in
                        if isPresented {
                            styledID = function.id
                        } else if styledID == function.id {
                            styledID = nil
                        }
                    },
                    onCommand: { perform($0, on: function.id) },
                    onAddSliders: { addSliders(for: function.id) },
                    onShowPoints: { onShowPoints(function.points) },
                    onChooseColor: { chooseColor(of: function.id) },
                    onStyleChange: { registerStyle(of: function.id, from: $0, "Color and Line") },
                    onSlide: { registerSliding(function.id, from: $0) }
                )
                .onSubmit { focusRow(after: function.id) }
                // Rows that were added or moved would otherwise be read out of order.
                .accessibilitySortPriority(-Double(functions.firstIndex { $0.id == function.id } ?? 0))
                Divider()
            }
        }
    }

    private var keyboardButton: some View {
        Button { isKeyboardPresented.toggle() } label: {
            GlassButtonLabel(
                title: "Math Keyboard",
                systemImage: isKeyboardPresented ? "keyboard.chevron.compact.down" : "keyboard"
            )
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .help(isKeyboardPresented ? "Close math keyboard" : "Type math symbols")
        .accessibilityValue(isKeyboardPresented ? "Open" : "Closed")
    }

    private var addMenu: some View {
        PopUpMenuButton(items: [
            .init(title: "Equation", systemImage: "function", action: addFunction),
            .init(title: "Table", systemImage: "tablecells", action: addTable),
            .init(title: "Text", systemImage: "note.text", action: addText),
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

    // MARK: Changing the rows

    private func addFunction() { add(.next(after: functions), named: "Add Equation") }
    private func addTable() { add(.nextTable(after: functions), named: "Add Table") }
    private func addText() { add(.nextNote(after: functions), named: "Add Text") }

    private func add(_ function: PlottedFunction, named name: String) {
        perform(.insert([function], at: functions.count), named: name)
        startEditing(function.fieldID)
    }

    private func addSliders(for id: PlottedFunction.ID) {
        guard let change = functions.addingMissingSliders(for: id) else { return }
        perform(change, named: "Add Sliders")
    }

    private var commands: SidebarCommands {
        SidebarCommands(
            row: editedID.map(state), isKeyboardPresented: isKeyboardPresented
        ) { command in
            switch command {
            case .addEquation: addFunction()
            case .addTable: addTable()
            case .addText: addText()
            case .toggleKeyboard: isKeyboardPresented.toggle()
            default: if let editedID { perform(command, on: editedID) }
            }
        }
    }

    /// The row being edited.
    private var editedID: PlottedFunction.ID? {
        functions.first { $0.hasField(focusedID) }?.id
    }

    private func state(of id: PlottedFunction.ID) -> RowState {
        let function = functions.first { $0.id == id }
        return RowState(
            isDrawable: function?.isDrawable == true, isVisible: function?.isVisible == true,
            isFirst: functions.first?.id == id, isLast: functions.last?.id == id
        )
    }

    private func perform(_ command: SidebarCommand, on id: PlottedFunction.ID) {
        guard let index = functions.firstIndex(where: { $0.id == id }) else { return }
        let function = functions[index]
        switch command {
        case .toggleVisibility:
            perform(
                .setVisible(id, !function.isVisible),
                named: "\(function.isVisible ? "Hide" : "Show") \(function.kind)"
            )
        case .chooseStyle:
            styledID = id
        case .moveUp:
            guard index > 0 else { return }
            perform(.move(id, before: functions[index - 1].id), named: "Move Row")
        case .moveDown:
            let next = functions.dropFirst(index + 2).first?.id
            perform(.move(id, before: next), named: "Move Row")
        case .remove:
            perform(.remove([id]), named: "Remove \(function.kind)")
        case .addEquation, .addTable, .addText, .toggleKeyboard:
            break
        }
    }

    // MARK: Undoing

    /// Changes the rows in a way that can be undone, and shows the row.
    private func perform(_ change: FunctionListChange, named name: String) {
        registerTyping()
        guard let reverse = functions.apply(change) else { return }
        registerUndo(reverse, named: name)
        trackTyping()
        revealedID = change.changedID
    }

    /// Undoing it can be redone in turn.
    private func registerUndo(_ change: FunctionListChange, named name: String) {
        guard let undoManager = windowReference.undoManager else { return }
        undoManager.registerStep(named: name) {
            undoManager.registerUndo(withTarget: windowReference) { _ in
                perform(change, named: name)
                onReveal()
            }
        }
    }

    /// Makes what was typed so far one change to undo, when leaving a field or before a change that
    /// would otherwise be undone first.
    private func registerTyping() {
        defer { trackTyping() }
        // While undoing, it would count as something to redo.
        guard let undoManager = windowReference.undoManager,
              !undoManager.isUndoing, !undoManager.isRedoing,
              let unedited, let function = functions.first(where: { $0.id == unedited.id }),
              function.typing != unedited.typing
        else { return }
        registerUndo(.setTyping(unedited.id, unedited.typing), named: "Typing")
        windowReference.forgetTyping()
    }

    private func trackTyping() {
        unedited = functions.first { $0.hasField(focusedID) }.map { ($0.id, $0.typing) }
    }

    /// The slider already changed the text of the row.
    private func registerSliding(_ id: PlottedFunction.ID, from text: String) {
        guard let index = functions.firstIndex(where: { $0.id == id }), functions[index].text != text
        else { return }
        let typing = functions[index].typing
        // What was typed before is a change of its own.
        functions[index].text = text
        perform(.setTyping(id, typing), named: "Change Value")
    }

    /// All choices in the color panel are one change, until it is opened again.
    private func chooseColor(of id: PlottedFunction.ID) {
        guard let function = functions.first(where: { $0.id == id }) else { return }
        var isRegistered = false
        ColorPanel.shared.open(with: function.color) { color in
            guard let index = functions.firstIndex(where: { $0.id == id }) else { return }
            if !isRegistered {
                isRegistered = true
                registerStyle(of: id, from: functions[index].style, "Color")
            }
            functions[index].customColor = color
        }
    }

    private func registerStyle(of id: PlottedFunction.ID, from style: CurveStyle, _ name: String) {
        registerTyping()
        registerUndo(.setStyle(id, style), named: "Change \(name)")
    }

    // MARK: Focus

    /// Waits for a new row to be there. It can't always take the focus from another field itself.
    private func startEditing(_ id: UUID) {
        Task { focusedID = id }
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

/// Lets people drag the rows to another place.
private struct ReorderContainer: ViewModifier {
    /// Gets the row to go before, or nil for the end.
    let onMove: (PlottedFunction.ID, PlottedFunction.ID?) -> Void

    func body(content: Content) -> some View {
        if #available(macOS 27, *) {
            content.reorderContainer(for: PlottedFunction.self) { difference in
                guard let id = difference.sources.first else { return }
                switch difference.destination.position {
                case .before(let nextID): onMove(id, nextID)
                case .end: onMove(id, nil)
                }
            }
        } else {
            content
        }
    }
}

private struct FunctionRow: View {
    /// Its place in the list, counting from 1.
    let number: Int
    @Binding var function: PlottedFunction
    let state: RowState
    let note: String?
    let trailingMargin: Double
    @FocusState.Binding var focusedID: UUID?
    @Binding var isStylePresented: Bool
    let onCommand: (SidebarCommand) -> Void
    let onAddSliders: () -> Void
    let onShowPoints: () -> Void
    let onChooseColor: () -> Void
    /// Gets the color and line from before the change.
    let onStyleChange: (CurveStyle) -> Void
    /// Gets the text from before moving the slider.
    let onSlide: (String) -> Void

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
                        onCommand(.toggleVisibility)
                    } label: {
                        NumberBadge(
                            number: number, color: function.color, isFilled: function.isVisible
                        )
                    }
                    .overlay { SecondaryClickArea { isStylePresented = true } }
                    .popover(isPresented: $isStylePresented, arrowEdge: .bottom) {
                        CurveStyleEditor(
                            function: $function, onChooseColor: onChooseColor,
                            onChange: onStyleChange
                        )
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

                Button { onCommand(.remove) } label: {
                    Image(systemName: "xmark")
                        .foregroundStyle(.note)
                }
                .smallButton()
                .help("Remove \(function.kind.lowercased())")
                .accessibilityLabel("Remove \(name.lowercased())")
                .frame(minHeight: function.isNote ? 22 : nil)
            }
            .font(.system(.title3, design: .serif))

            if let message = function.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.note)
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
                ParameterSlider(slider: slider, text: $function.text, onSlide: onSlide)
            } else if let note {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.note)
            }
        }
        .buttonStyle(.borderless)
        .padding([.vertical, .leading], 12)
        .padding(.trailing, trailingMargin)
        // The primary color fades in a sidebar of an inactive window.
        .background(Color(nsColor: .textColor).opacity(function.hasField(focusedID) ? 0.08 : 0))
        .contentShape(.rect)
        .contextMenu { RowMenu(row: state, perform: onCommand) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
        .onAppear {
            // A new row is ready to type in. Its field can't take focus any earlier than this.
            let isNew = function.table?.isBlank ?? (function.noteText ?? function.text).isEmpty
            if isNew { focusedID = function.fieldID }
        }
    }

    /// Notes have no number.
    private var name: String {
        function.isNote ? function.kind : "\(function.kind) \(number)"
    }

    /// Text with a typeset preview while editing, and only the typeset function afterwards.
    private var editor: some View {
        VStack(alignment: .leading, spacing: 6) {
            let statement = function.statement
            let showsText = isEditing || statement == nil

            ZStack(alignment: .leadingFirstTextBaseline) {
                // Stays in place when hidden, so it can take focus from the keyboard.
                // A title would show up as placeholder text.
                TextField(
                    "", text: $function.text,
                    prompt: Text("Enter an equation").foregroundStyle(.note)
                )
                    .accessibilityLabel("Function \(number)")
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .focused($focusedID, equals: function.id)
                    .opacity(showsText ? 1 : 0)
                    .allowsHitTesting(showsText)

                if let statement, !showsText {
                    FormulaView(statement: statement, text: function.text)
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
                FormulaView(statement: statement, text: function.text)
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
    /// Called at the end, with the text from the start.
    let onSlide: (String) -> Void
    @State private var oldText: String?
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
        } onEditingChanged: { isEditing in
            if isEditing {
                oldText = text
            } else if let oldText {
                self.oldText = nil
                onSlide(oldText)
            }
        }
        .labelsHidden()
        .controlSize(.small)
        .help("To change the range, write \(slider.name) = 2 for 0 <= \(slider.name) <= 5")
    }

    private func label(_ value: Double) -> some View {
        Text(value, format: .number.precision(.fractionLength(0...2)))
            .font(.caption.monospacedDigit())
            .foregroundStyle(.note)
    }
}

/// A small symbol. Takes clicks on some of the space around it too, and shows where they go.
private struct SmallButtonStyle: ButtonStyle {
    /// How far clicks count beyond the symbol.
    static let overhang = 8.0
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? 1 : 0.4)
            .frame(width: 28, height: 28)
            .background(
                .primary.opacity(
                    !isEnabled ? 0 : configuration.isPressed ? 0.2 : isHovered ? 0.12 : 0
                ),
                in: .circle
            )
            .contentShape(.rect)
            .onHover { isHovered = $0 }
    }
}

extension View {
    /// Takes no more space than its symbol. A style can't do this, as clicks around it would miss.
    func smallButton() -> some View {
        buttonStyle(SmallButtonStyle()).padding(-SmallButtonStyle.overhang)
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
            .foregroundStyle(isFilled ? AnyShapeStyle(numberColor) : AnyShapeStyle(.note))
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
