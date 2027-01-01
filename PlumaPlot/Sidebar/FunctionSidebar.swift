//
//  FunctionSidebar.swift
//  PlumaPlot
//

import SwiftUI

/// The editable list of functions, with a row of buttons and the math keyboard below it.
struct FunctionSidebar<Buttons: View>: View {
    @Binding var functions: [PlottedFunction]
    /// Which graph they are for.
    var dimensions = GraphDimensions.two
    /// A function to start editing, set from elsewhere.
    @Binding var editRequest: PlottedFunction.ID?
    /// Something to know about a function, shown below it.
    var note: (PlottedFunction) -> String? = { _ in nil }
    /// Moves the graph to the points of a table.
    var onShowPoints: (PlottedFunction) -> Void = { _ in }
    /// Brings the sidebar into view, as something in it was undone or redone.
    var onReveal: () -> Void = {}
    /// Something to do from the menu bar, which can come before the sidebar is there.
    var commandRequest: Binding<SidebarCommand?> = .constant(nil)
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
    /// Whether functions are typed the way they look, rather than as text.
    @AppStorage(AppSettings.usesNaturalInput) private var usesNaturalInput
    /// Pressed, but not typed yet.
    @State private var pendingKeys: [MathKey] = []
    @State private var windowReference = WindowReference()
    @State private var scrollerStyle = NSScroller.preferredScrollerStyle
    @State private var drag: RowDrag?
    @State private var spans: [PlottedFunction.ID: RowDrag.Span] = [:]
    @State private var scroll = RowScroll()
    @State private var scrollPosition = ScrollPosition()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        VStack(spacing: 0) {
            TitleBarBorder()
            list
            Divider()
            VStack(spacing: 10) {
                if isKeyboardPresented { MathKeyboard(onKey: type) }
                HStack {
                    buttons
                    Spacer()
                    NaturalInputButton(subject: "functions")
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
        .onChange(of: focusedID) {
            if let focusedID { lastEditedID = focusedID }
            registerTyping()
        }
        .keepsFocusWithNaturalInput($focusedID, in: windowReference) { id in
            functions.contains { $0.id == id && $0.table == nil && !$0.isNote }
        }
        .background {
            // Without a value, the hidden sidebar of another mode could take the place of this one.
            if isEnabled { Color.clear.focusedSceneValue(\.sidebarCommandTarget, commandTarget) }
        }
        .onChange(of: editRequest, initial: true) {
            if let editRequest { startEditing(editRequest) }
            editRequest = nil
        }
        .onChange(of: commandRequest.wrappedValue, initial: true) { _, command in
            guard let command else { return }
            commandRequest.wrappedValue = nil
            perform(command)
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) { rows }
                    .overlay(alignment: .top) {
                        if let gap { RowInsertionLine().frame(height: 0).offset(y: gap.height) }
                    }
                    .coordinateSpace(.named(Self.rowSpace))
                    // Without rows, it would only be as wide as the button.
                    .frame(maxWidth: .infinity)
            }
            .scrollPosition($scrollPosition)
            .onScrollGeometryChange(for: RowScroll.self, of: RowScroll.init) { scroll = $1 }
            .coordinateSpace(.named(FunctionRow.listSpace))
            .background {
                if let drag, drag.scrollSpeed(height: scroll.height) != 0 { FrameClock(onFrame: scrollWhileDragging) }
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
                if let editedFunction { proxy.scrollTo(editedFunction.id) }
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

    private var rows: some View {
        ForEach($functions) { $function in
            let isDragged = drag?.id == function.id
            VStack(spacing: 0) {
                FunctionRow(
                    number: functions.number(of: function.id),
                    function: $function,
                    state: state(of: function),
                    note: note(function),
                    usesNaturalInput: usesNaturalInput,
                    trailingMargin: trailingMargin,
                    isDragged: isDragged,
                    focusedID: $focusedID,
                    isStylePresented: Binding { styledID == function.id } set: { isPresented in
                        // Another one may be open by the time this one closes.
                        guard isPresented || styledID == function.id else { return }
                        styledID = isPresented ? function.id : nil
                    },
                    onCommand: { perform($0, on: function.id) },
                    onChooseColor: { chooseColor(of: function.id) },
                    onStyleChange: { registerStyle(of: function.id, from: $0, "Color and Line") },
                    onSlide: { registerSliding(function.id, from: $0) },
                    onSubmit: { focusRow(after: function.id) },
                    onDrag: { drag(function.id, from: $0, to: $1) },
                    onDragEnd: { endDrag(isDropped: $0) }
                )
                .onSubmit { focusRow(after: function.id) }
                // Rows that were added or moved would otherwise be read out of order.
                .accessibilitySortPriority(-Double(functions.firstIndex { $0.id == function.id } ?? 0))
                Divider()
                    .opacity(isDragged ? 0 : 1)
            }
            .offset(y: isDragged ? dragOffset : 0)
            .onGeometryChange(for: RowDrag.Span.self) { geometry in
                let frame = geometry.frame(in: .named(Self.rowSpace))
                return RowDrag.Span(top: frame.minY, bottom: frame.maxY)
            } action: { spans[function.id] = $0 }
            // On top of the others.
            .zIndex(isDragged ? 1 : 0)
        }
    }

    private var keyboardButton: some View {
        GlassButton(
            title: "Math Keyboard",
            systemImage: isKeyboardPresented ? "keyboard.chevron.compact.down" : "keyboard",
            help: isKeyboardPresented ? "Close math keyboard" : "Type math symbols", command: .toggleKeyboard
        ) { isKeyboardPresented.toggle() }
        .accessibilityValue(isKeyboardPresented ? "Open" : "Closed")
    }

    private var addMenu: some View {
        PopUpMenuButton(items: [
            .init(title: "Equation", systemImage: "function", action: addFunction),
            .init(title: "Table", systemImage: "tablecells", action: addTable),
            .init(title: "Text", systemImage: PlottedFunction.noteSymbol, action: addText),
        ]) {
            GlassButtonLabel(title: "Add Row", systemImage: "plus")
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .help("Add an equation, a table or text")
    }

    // MARK: Dragging a row

    private static var rowSpace: String { "Rows" }

    private var gap: RowDrag.Gap? {
        drag?.gap(in: functions.map(\.id), spans: spans, scrolled: scroll.offset)
    }

    private var dragOffset: Double {
        drag?.offset(in: functions.map(\.id), spans: spans, scrolled: scroll.offset) ?? 0
    }

    /// Both are measured in the visible part of the list.
    private func drag(_ id: PlottedFunction.ID, from start: Double, to pointer: Double) {
        if drag?.id == id {
            drag?.pointer = pointer
        } else if let span = spans[id] {
            drag = RowDrag(id: id, grabOffset: start + scroll.offset - span.top, pointer: pointer)
        }
    }

    private func endDrag(isDropped: Bool) {
        guard let drag else { return }
        let gap = gap
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
            self.drag = nil
            if isDropped, let gap { perform(.move(drag.id, before: gap.nextID), named: "Move Row") }
        }
    }

    /// Goes on while the pointer rests at the edge.
    private func scrollWhileDragging(for seconds: Double) {
        guard let drag else { return }
        let offset = (scroll.offset + drag.scrollSpeed(height: scroll.height) * seconds).clamped(to: scroll.range)
        if offset != scroll.offset { scrollPosition.scrollTo(y: offset) }
    }

    // MARK: Math keyboard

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
        if let field = windowReference.activeField {
            pendingKeys.forEach(field.type)
            return
        }
        if functions.allSatisfy(\.isNote) { addFunction() }
        let target = functions.contains { $0.hasField(lastEditedID) }
            ? lastEditedID : functions.last { !$0.isNote }?.fieldID

        // The field takes the focus a moment later.
        for _ in 0..<100 {
            focusedID = target
            try? await Task.sleep(for: .milliseconds(20))
            guard let field = windowReference.activeField else { continue }
            // Taking the focus selects all of the text.
            field.moveCursorToEnd()
            pendingKeys.forEach(field.type)
            return
        }
    }

    // MARK: Changing the rows

    private func addFunction() { add(.next(after: functions, for: dimensions), named: "Add Equation") }
    private func addTable() { add(.nextTable(after: functions, for: dimensions), named: "Add Table") }
    private func addText() { add(.nextNote(after: functions, for: dimensions), named: "Add Text") }

    private func add(_ function: PlottedFunction, named name: String) {
        perform(.insert([function], at: functions.count), named: name)
        startEditing(function.fieldID)
    }

    private var commandTarget: SidebarCommandTarget {
        SidebarCommandTarget(
            row: editedFunction.map(state), isKeyboardPresented: isKeyboardPresented, perform: perform
        )
    }

    private func perform(_ command: SidebarCommand) {
        switch command {
        case .addEquation: addFunction()
        case .addTable: addTable()
        case .addText: addText()
        case .toggleKeyboard: isKeyboardPresented.toggle()
        default: if let editedFunction { perform(command, on: editedFunction.id) }
        }
    }

    private var editedFunction: PlottedFunction? { functions.first { $0.hasField(focusedID) } }

    private func state(of function: PlottedFunction) -> RowState {
        RowState(
            isDrawable: function.isDrawable, isVisible: function.isVisible,
            isFirst: functions.first?.id == function.id, isLast: functions.last?.id == function.id,
            canAddSliders: !function.missingSliders.isEmpty, hasPoints: function.hasPoints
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
        case .addSliders:
            if let change = functions.addingMissingSliders(for: id) { perform(change, named: "Add Sliders") }
        case .showPoints:
            onShowPoints(function)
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
        undoManager.registerStep(named: name, withTarget: windowReference) { _ in
            perform(change, named: name)
            onReveal()
        }
    }

    /// Makes what was typed so far one change to undo, when leaving a field or before a change that
    /// would otherwise be undone first.
    private func registerTyping() {
        defer { trackTyping() }
        guard windowReference.undoManager?.isUndoingOrRedoing == false, let unedited,
              let function = functions.first(where: { $0.id == unedited.id }),
              function.typing != unedited.typing
        else { return }
        registerUndo(.setTyping(unedited.id, unedited.typing), named: "Typing")
        windowReference.forgetTyping()
    }

    private func trackTyping() { unedited = editedFunction.map { ($0.id, $0.typing) } }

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

private struct FunctionRow: View {
    /// Its place in the list, counting from 1.
    let number: Int
    @Binding var function: PlottedFunction
    let state: RowState
    let note: String?
    let usesNaturalInput: Bool
    let trailingMargin: Double
    let isDragged: Bool
    @FocusState.Binding var focusedID: UUID?
    @Binding var isStylePresented: Bool
    let onCommand: (SidebarCommand) -> Void
    let onChooseColor: () -> Void
    /// Gets the color and line from before the change.
    let onStyleChange: (CurveStyle) -> Void
    /// Gets the text from before moving the slider.
    let onSlide: (String) -> Void
    /// Called by Return. Text fields do so on their own.
    let onSubmit: () -> Void
    /// Gets where the pointer was at first and where it is, from the top of the list.
    let onDrag: (Double, Double) -> Void
    /// Gets whether the row is dropped, rather than going back.
    let onDragEnd: (Bool) -> Void

    static let listSpace = "List"
    /// Whether there are other rows.
    private var isMovable: Bool { !(state.isFirst && state.isLast) }
    private var isEditing: Bool { focusedID == function.id }
    @GestureState private var isDragging = false
    @GestureState private var isPressed = false
    /// Whether the row was pressed for long enough to be picked up, but hasn't been dragged yet.
    @State private var isHeld = false
    /// Until the mouse button is let go. The row is still under the pointer then, which would count as a click.
    @State private var wasDragged = false
    @Environment(\.isEnabled) private var isEnabled

    private var dragging: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.listSpace))
            .updating($isDragging) { _, isDragging, _ in isDragging = true }
            .onChanged {
                wasDragged = true
                onDrag($0.startLocation.y, $0.location.y)
            }
            .onEnded { _ in onDragEnd(true) }
    }

    /// A click hides the function. Holding the row picks it up, and moving picks it up right away.
    private var handle: some View {
        handleButton
            .overlay { Color.black.opacity(isPressed ? 0.15 : 0).allowsHitTesting(false) }
            // A button would keep the drag to itself.
            .highPriorityGesture(dragging, isEnabled: isMovable)
            // Neither of them tells when it is pressed, as they wait for each other.
            .simultaneousGesture(
                DragGesture(minimumDistance: 0).updating($isPressed) { _, isPressed, _ in isPressed = true }
            )
            .task(id: isPressed) {
                guard isPressed, isMovable else { return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                wasDragged = true
                isHeld = true
            }
            .onChange(of: isPressed) { if !isPressed { release() } }
            .pointerStyle(isDragged || isHeld ? .grabActive : isMovable ? .grabIdle : nil)
            .help(handleHelp)
            // Before the rest of the row.
            .accessibilitySortPriority(1)
    }

    @ViewBuilder private var handleButton: some View {
        if function.isDrawable {
            Button {
                if !wasDragged { onCommand(.toggleVisibility) }
            } label: {
                RowHandle(number: number, color: function.color, isFilled: function.isVisible)
            }
            .buttonStyle(.plain)
            .overlay { SecondaryClickArea { isStylePresented = true } }
            .popover(isPresented: $isStylePresented, arrowEdge: .bottom) {
                CurveStyleEditor(
                    function: $function, onChooseColor: onChooseColor, onChange: onStyleChange
                )
            }
            .accessibilityLabel("\(function.isVisible ? "Hide" : "Show") function \(number)")
            .accessibilityAction(named: "Change color and line") { isStylePresented = true }
        } else {
            // Nothing to hide, and no color on the graph. The row has actions for moving it.
            RowHandle(number: function.isNote ? nil : number, color: nil, isFilled: false)
                .accessibilityHidden(true)
        }
    }

    private var handleHelp: String {
        guard function.isDrawable else { return isMovable ? "Drag to move" : "" }
        return (function.isVisible ? "Hide on graph" : "Show on graph")
            + (isMovable ? " (drag to move, right-click for color and line)" : " (right-click for color and line)")
    }

    /// The button counts the click at about the same time, so it has to know a little longer.
    private func release() {
        isHeld = false
        Task { if !isDragging, !isPressed { wasDragged = false } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: function.isNote ? .top : .firstTextBaseline, spacing: 8) {
                if let noteText = function.noteText {
                    NoteEditor(text: Binding { noteText } set: { function.noteText = $0 })
                        .focused($focusedID, equals: function.id)
                } else if let table = function.table {
                    TableEditor(
                        number: number, function: $function, table: table, focusedID: $focusedID,
                        onShowPoints: { onCommand(.showPoints) }
                    )
                } else if usesNaturalInput {
                    naturalEditor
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

            if let message = errorMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.note)
                if !function.missingSliders.isEmpty {
                    let isOne = function.missingSliders.count == 1
                    Button(isOne ? "Add Slider" : "Add Sliders", systemImage: "slider.horizontal.3") {
                        onCommand(.addSliders)
                    }
                    .buttonStyle(.bordered)
                    .help("Add a value to change with a slider")
                }
            } else if case .slider(let slider) = function.statement {
                ParameterSlider(slider: slider, text: $function.text, onSlide: onSlide)
            } else if let note {
                Text(note).formNote()
            }
        }
        .buttonStyle(.borderless)
        .frame(minHeight: 22)
        .padding(.vertical, 12)
        .padding(.leading, RowHandle.width + 8)
        .padding(.trailing, trailingMargin)
        // As high as the rest makes the row.
        .overlay(alignment: .leading) { handle }
        // The primary color fades in a sidebar of an inactive window.
        .background(Color(nsColor: .textColor).opacity(function.hasField(focusedID) ? 0.08 : 0))
        .background { if isDragged || isHeld { Rectangle().fill(.regularMaterial).shadow(radius: 5, y: 2) } }
        .opacity(isDragged ? 0.9 : 1)
        .contentShape(.rect)
        // Text, cells and sliders have their own.
        .gesture(dragging, isEnabled: isMovable)
        // Also when the drag is canceled, which doesn't end it.
        .onChange(of: isDragging) {
            guard !isDragging else { return }
            onDragEnd(false)
            release()
        }
        .contextMenu { RowMenu(row: state, perform: onCommand) }
        .accessibilityGroup(name)
        .accessibilityActions {
            if !state.isFirst { Button("Move Up") { onCommand(.moveUp) } }
            if !state.isLast { Button("Move Down") { onCommand(.moveDown) } }
        }
        .onAppear {
            // A new row is ready to type in. Its field can't take focus any earlier than this.
            let isNew = function.table?.isBlank ?? (function.noteText ?? function.text).isEmpty
            // The sidebar of another mode is there as well, but hidden.
            if isNew, isEnabled { focusedID = function.fieldID }
        }
    }

    private var errorMessage: String? {
        guard let message = function.errorMessage else { return nil }
        return usesNaturalInput && function.table == nil
            ? NaturalInput.message(message, for: function.text, in: function.dimensions.vocabulary)
            : message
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

                if let statement, !showsText { finished(statement) }
            }
            if let statement, showsText {
                FormulaView(statement: statement, text: function.text)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Always typeset. Only several pieces look different afterwards, as they go below each other.
    private var naturalEditor: some View {
        let pieces = isEditing ? nil : function.statement.flatMap { $0.hasSeveralPieces ? $0 : nil }
        return ZStack(alignment: .leadingFirstTextBaseline) {
            MathField(
                "Function \(number)", text: $function.text, prompt: "Enter an equation",
                in: function.dimensions.vocabulary, onSubmit: onSubmit
            )
            .focused($focusedID, equals: function.id)
            .opacity(pieces == nil ? 1 : 0)
            .allowsHitTesting(pieces == nil)

            if let pieces { finished(pieces) }
        }
    }

    /// The function while it isn't edited. Click it to do so.
    private func finished(_ statement: MathStatement) -> some View {
        FormulaView(statement: statement, text: function.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .onTapGesture { if !wasDragged { focusedID = function.id } }
            .pointerStyle(.horizontalText)
            .accessibilityElement()
            .accessibilityLabel("Function \(number)")
            .accessibilityValue(function.text)
            .accessibilityHint("Edits the function")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { focusedID = function.id }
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
            value: Binding { slider.value } set: { value in
                let newText = SliderDefinition.text(text, withValue: value, in: range)
                dragged = (newText, range)
                text = newText
            },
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

/// The colored end of a row, as high as the row. Shows its number, and only an outline while the function is
/// hidden.
struct RowHandle: View {
    static let width = 42.0

    /// Text has none.
    let number: Int?
    /// Missing if nothing is on the graph.
    let color: Color?
    let isFilled: Bool
    @Environment(\.self) private var environment

    var body: some View {
        Group {
            if let number {
                Text(number, format: .number)
                    .font(.callout.weight(.semibold).monospacedDigit())
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 3)
            } else {
                Image(systemName: PlottedFunction.noteSymbol).font(.title3)
            }
        }
        .foregroundStyle(numberColor.map(AnyShapeStyle.init) ?? AnyShapeStyle(.note))
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background {
            if let color {
                Rectangle().fill(color.opacity(isFilled ? 1 : 0.12))
                if !isFilled { Rectangle().strokeBorder(color, lineWidth: 2) }
            } else {
                // The primary color fades in a sidebar of an inactive window.
                Color(nsColor: .textColor).opacity(0.05)
            }
        }
        .contentShape(.rect)
    }

    /// Black or white, whichever has more contrast with the background.
    private var numberColor: Color? {
        guard isFilled, let color = color?.resolve(in: environment) else { return nil }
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
