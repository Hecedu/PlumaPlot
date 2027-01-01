//
//  MathField.swift
//  PlumaPlot
//

import SwiftUI

/// Edits plain text as typeset math. As wide as it can be, and as high as the math.
struct MathField: View {
    /// Room for italics that lean out of their box, and for the cursor at the edges.
    static let margin: CGFloat = 2

    @Binding private var text: String
    private let title: String
    private let prompt: String
    private let onSubmit: () -> Void
    @State private var model: MathFieldModel
    /// The same as that of the finished function.
    @ScaledMetric(relativeTo: .title3) private var fontSize = 18.0

    /// - Parameter vocabulary: The names that have a meaning in it.
    init(
        _ title: String, text: Binding<String>, prompt: String, in vocabulary: MathVocabulary = .real,
        onSubmit: @escaping () -> Void
    ) {
        self.title = title
        _text = text
        self.prompt = prompt
        self.onSubmit = onSubmit
        _model = State(initialValue: MathFieldModel(text: text.wrappedValue, in: vocabulary))
    }

    var body: some View {
        let box = model.box(for: model.editor.root, fontSize: fontSize)
        // With room for the cursor everywhere, so the row doesn't jump as it moves.
        let ascent = box.rowLayouts.reduce(box.ascent) { max($0, $1.cursorFrame(at: 0).maxY) }
        let descent = box.rowLayouts.reduce(box.descent) { max($0, -$1.cursorFrame(at: 0).minY) }

        MathFieldRepresentable(
            model: model, editor: model.editor, fontSize: fontSize,
            baseline: descent + Self.margin, title: title, prompt: prompt,
            onChange: { text = $0 }, onSubmit: onSubmit
        )
        .frame(maxWidth: .infinity)
        .frame(height: ascent + descent + 2 * Self.margin)
        .alignmentGuide(.firstTextBaseline) { _ in ascent + Self.margin }
        .overlay(alignment: .leadingFirstTextBaseline) {
            if model.editor.root.atoms.isEmpty {
                Text(prompt)
                    .foregroundStyle(.note)
                    .lineLimit(1)
                    .padding(.leading, Self.margin)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: text) { model.update(text) }
    }
}

private struct MathFieldRepresentable: NSViewRepresentable {
    let model: MathFieldModel
    /// Only so that the view is updated with it.
    let editor: MathEditor
    let fontSize: CGFloat
    let baseline: CGFloat
    let title: String
    let prompt: String
    let onChange: (String) -> Void
    let onSubmit: () -> Void

    func makeNSView(context: Context) -> MathFieldView { MathFieldView(model: model) }

    func updateNSView(_ view: MathFieldView, context: Context) {
        model.onChange = onChange
        view.onSubmit = onSubmit
        view.fontSize = fontSize
        view.baseline = baseline
        view.setAccessibilityLabel(title)
        view.setAccessibilityPlaceholderValue(prompt)
        view.refresh()
    }
}

/// Draws the math and the cursor, and passes on what is typed.
final class MathFieldView: NSView {
    let model: MathFieldModel
    var onSubmit: () -> Void = {}
    var fontSize: CGFloat = 18
    /// The distance of the baseline from the bottom.
    var baseline: CGFloat = 6

    /// What an input method is still composing.
    private var markedText = ""
    /// How much of the math is hidden on the left, if it doesn't fit.
    private var scrollOffset: CGFloat = 0
    private let indicator = NSTextInsertionIndicator()

    init(model: MathFieldModel) {
        self.model = model
        super.init(frame: .zero)
        clipsToBounds = true
        focusRingType = .none
        indicator.displayMode = .hidden
        addSubview(indicator)
        setAccessibilityElement(true)
        setAccessibilityRole(.textField)
        setAccessibilityHelp("Use the arrow keys to move between the parts of the math.")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var isActive: Bool { window?.firstResponder === self }

    // MARK: Layout

    /// With what is being composed.
    private var shownEditor: MathEditor {
        guard !markedText.isEmpty else { return model.editor }
        var editor = model.editor
        editor.insert(markedText.map(MathAtom.symbol))
        return editor
    }

    private var box: MathBox { model.box(for: shownEditor.root, fontSize: fontSize) }

    private var visibleWidth: CGFloat { max(0, bounds.width - 2 * MathField.margin) }

    /// Shrinks a little to fit, like a finished function.
    private func scale(of box: MathBox) -> CGFloat {
        box.width > visibleWidth && box.width > 0
            ? max(FormulaView.smallestScale, visibleWidth / box.width) : 1
    }

    /// From the math to the view.
    private func transform(of box: MathBox) -> CGAffineTransform {
        let scale = scale(of: box)
        return CGAffineTransform(
            a: scale, b: 0, c: 0, d: scale, tx: MathField.margin - scrollOffset, ty: baseline
        )
    }

    /// Where the cursor is, in the math.
    private func cursorFrame(at position: MathPosition, in box: MathBox) -> CGRect {
        guard let layout = box.rowLayout(at: position.path),
              layout.cursorStops.indices.contains(position.offset) else { return .zero }
        return layout.cursorFrame(at: position.offset)
    }

    /// The cursor as it is on screen, for the tests.
    var cursorFrame: CGRect { indicator.frame }

    /// Shows the math as it is now, with the cursor in view.
    func refresh() {
        let box = box, scale = scale(of: box)
        let overflow = max(0, box.width * scale - visibleWidth)
        let cursor = cursorFrame(at: shownEditor.cursor, in: box)
        if isActive {
            let x = cursor.minX * scale
            // Some of what is next to it stays in view as well.
            let room = min(12, visibleWidth / 4)
            scrollOffset = scrollOffset.clamped(to: x + room - visibleWidth...x - room)
        } else {
            scrollOffset = 0
        }
        scrollOffset = scrollOffset.clamped(to: 0...overflow)
        toolTip = overflow > 0 ? model.text : nil

        let frame = cursor.applying(transform(of: box))
        let width: CGFloat = 2
        indicator.frame = CGRect(
            x: (frame.minX - width / 2).clamped(to: 0...max(0, bounds.width - width)), y: frame.minY,
            width: width, height: frame.height
        )
        let mode: NSTextInsertionIndicator.DisplayMode =
            isActive && !model.editor.hasSelection ? .automatic : .hidden
        if indicator.displayMode != mode { indicator.displayMode = mode }
        needsDisplay = true
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        refresh()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let box = box
        context.saveGState()
        defer { context.restoreGState() }
        context.concatenate(transform(of: box))

        if isActive, model.editor.hasSelection { drawSelection(of: box, in: context) }
        for layout in box.rowLayouts where layout.isEmpty && !layout.path.isEmpty {
            let shape = CGPath(
                roundedRect: layout.frame.insetBy(dx: 0.05 * layout.em, dy: 0),
                cornerWidth: 0.08 * layout.em, cornerHeight: 0.08 * layout.em, transform: nil
            )
            context.setFillColor(NSColor.textColor.withAlphaComponent(0.1).cgColor)
            context.setStrokeColor(NSColor.textColor.withAlphaComponent(0.55).cgColor)
            context.setLineWidth(1)
            context.addPath(shape)
            context.drawPath(using: .fillStroke)
        }

        context.addPath(box.path)
        context.setFillColor(NSColor.textColor.cgColor)
        context.fillPath()

        if !markedText.isEmpty {
            // Underlined, as in text.
            var start = shownEditor.cursor
            start.offset -= markedText.count
            let end = cursorFrame(at: shownEditor.cursor, in: box)
            let x = cursorFrame(at: start, in: box).minX
            context.fill(CGRect(x: x, y: end.minY, width: end.minX - x, height: 1))
        }
    }

    private func drawSelection(of box: MathBox, in context: CGContext) {
        let (path, range) = model.editor.selection
        guard let layout = box.rowLayout(at: path) else { return }
        let color = window?.isKeyWindow == true
            ? NSColor.selectedTextBackgroundColor : .unemphasizedSelectedTextBackgroundColor
        // As high as the parts of what is selected.
        let frame = box.rowLayouts.filter { inner in
            inner.path.starts(with: path)
                && (inner.path.count == path.count || range.contains(inner.path[path.count].atom))
        }.reduce(CGRect.null) { $0.union($1.frame).union($1.cursorFrame(at: 0)) }
        let start = layout.cursorStops[range.lowerBound], end = layout.cursorStops[range.upperBound]
        context.setFillColor(color.cgColor)
        context.fill(CGRect(
            x: layout.origin.x + start, y: frame.minY, width: end - start, height: frame.height
        ))
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    // MARK: Focus

    override var acceptsFirstResponder: Bool { true }

    /// The window only has it as its first responder, or no longer, a moment later.
    private func refreshSoon() {
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    override func becomeFirstResponder() -> Bool {
        refreshSoon()
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        unmarkText()
        model.forgetTyping()
        model.edit { $0.move(to: $0.cursor) }
        refreshSoon()
        return true
    }

    override var undoManager: UndoManager? { model.undoManager }

    // MARK: Mouse

    /// The place closest to a point of the view.
    func position(at point: NSPoint) -> MathPosition {
        let box = box
        let point = point.applying(transform(of: box).inverted())
        var path: [MathPosition.Step] = []
        while let layout = box.rowLayout(at: path) {
            let x = point.x - layout.origin.x, stops = layout.cursorStops
            let atoms = model.editor.row(at: path).atoms
            // Inside of a symbol that has parts?
            if let index = atoms.indices.first(where: { stops[$0]..<stops[$0 + 1] ~= x }),
               let part = part(of: atoms[index], at: path, index: index, closestTo: point, in: box) {
                path.append(.init(atom: index, part: part))
                continue
            }
            return MathPosition(path: path, offset: layout.nearestStop(to: point.x))
        }
        return MathPosition()
    }

    private func part(
        of atom: MathAtom, at path: [MathPosition.Step], index: Int, closestTo point: CGPoint,
        in box: MathBox
    ) -> Int? {
        let frames = atom.parts.indices.compactMap {
            box.rowLayout(at: path + [.init(atom: index, part: $0)])?.frame
        }
        guard frames.count == atom.parts.count, let first = frames.first else { return nil }
        switch atom {
        case .symbol:
            return nil
        case .fraction:
            // The space at its sides goes before or after it.
            let edges = min(first.minX, frames[1].minX) - 3...max(first.maxX, frames[1].maxX) + 3
            guard edges.contains(point.x) else { return nil }
            return point.y > (first.minY + frames[1].maxY) / 2 ? 0 : 1
        case .exponent:
            return point.y > first.minY - 2 ? 0 : nil
        case .root, .fenced:
            return (first.minX...first.maxX).contains(point.x) ? 0 : nil
        }
    }

    override func mouseDown(with event: NSEvent) {
        if !isActive { window?.makeFirstResponder(self) }
        inputContext?.discardMarkedText()
        unmarkText()
        let position = position(at: convert(event.locationInWindow, from: nil))
        var dragStart: MathPosition?
        model.edit { editor in
            switch event.clickCount {
            case 0, 1:
                editor.move(to: position, isSelecting: event.modifierFlags.contains(.shift))
                dragStart = editor.anchor ?? editor.cursor
            case 2: editor.selectWord(at: position)
            default: editor.selectAll()
            }
        }
        refresh()
        followMouse(from: dragStart)
    }

    /// Selects until the button is released. Like in a text field, the list never gets to see it, as it
    /// would move the whole row.
    private func followMouse(from start: MathPosition?) {
        window?.trackEvents(
            matching: [.leftMouseDragged, .leftMouseUp], timeout: NSEvent.foreverDuration,
            mode: .eventTracking
        ) { event, stop in
            guard let event, event.type == .leftMouseDragged else {
                stop.pointee = true
                return
            }
            guard let start else { return }
            let position = position(at: convert(event.locationInWindow, from: nil))
            model.edit { $0.select(from: start, to: position) }
            refresh()
        }
    }

    /// Sideways, if it doesn't fit. Everything else scrolls the list.
    override func scrollWheel(with event: NSEvent) {
        let box = box
        let overflow = box.width * scale(of: box) - visibleWidth
        guard overflow > 0, abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else {
            super.scrollWheel(with: event)
            return
        }
        let factor: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 10
        scrollOffset = (scrollOffset - event.scrollingDeltaX * factor).clamped(to: 0...overflow)
        indicator.displayMode = .hidden
        needsDisplay = true
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .iBeam) }

    override func menu(for event: NSEvent) -> NSMenu? {
        if !isActive { window?.makeFirstResponder(self) }
        let menu = NSMenu()
        for (title, action) in [
            ("Cut", #selector(cut(_:))), ("Copy", #selector(copy(_:))), ("Paste", #selector(paste(_:))),
            ("Select All", #selector(selectAll(_:))),
        ] {
            if action == #selector(selectAll(_:)) { menu.addItem(.separator()) }
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        return menu
    }

    // MARK: Keys

    override func keyDown(with event: NSEvent) {
        NSCursor.setHiddenUntilMouseMoves(true)
        // On many keyboards, ^ waits for a letter to go on. Here it stands for itself.
        if markedText.isEmpty, event.characters?.isEmpty == true,
           KeyboardLayout.current?.character(for: event) == "^" {
            type("^")
            return
        }
        interpretKeyEvents([event])
    }

    private func type(_ character: Character) {
        if !model.type(character) { NSSound.beep() }
        didEdit()
    }

    private func edit(_ change: (inout MathEditor) -> Void) {
        model.edit(change)
        didEdit()
    }

    private func didEdit() {
        refresh()
        NSAccessibility.post(element: self, notification: .valueChanged)
    }

    /// Moves the cursor or the selection, and tells VoiceOver where it went.
    private func move(_ change: (inout MathEditor) -> Void) {
        let old = model.editor.cursor
        model.edit(change)
        refresh()
        if let description = model.editor.description(movedFrom: old) {
            AccessibilityNotification.Announcement(description).post()
        }
    }

    private func move(_ direction: MathEditor.Direction, isSelecting: Bool) {
        let box = box
        move { editor in
            editor.move(direction, isSelecting: isSelecting) { path, position in
                let x = cursorFrame(at: position, in: box).minX
                return box.rowLayout(at: path)?.nearestStop(to: x) ?? 0
            }
        }
    }

    override func doCommand(by selector: Selector) {
        // Each movement has a twin that selects on the way.
        let name = NSStringFromSelector(selector), isSelecting = name.contains("AndModifySelection")
        switch Selector(name.replacing("AndModifySelection", with: "")) {
        case #selector(moveLeft(_:)), #selector(moveBackward(_:)): move(.left, isSelecting: isSelecting)
        case #selector(moveRight(_:)), #selector(moveForward(_:)): move(.right, isSelecting: isSelecting)
        case #selector(moveUp(_:)): move(.up, isSelecting: isSelecting)
        case #selector(moveDown(_:)): move(.down, isSelecting: isSelecting)
        case #selector(moveWordLeft(_:)), #selector(moveWordBackward(_:)):
            move { $0.moveByWord(isForward: false, isSelecting: isSelecting) }
        case #selector(moveWordRight(_:)), #selector(moveWordForward(_:)):
            move { $0.moveByWord(isForward: true, isSelecting: isSelecting) }
        case #selector(moveToBeginningOfLine(_:)), #selector(moveToLeftEndOfLine(_:)),
             #selector(moveToBeginningOfParagraph(_:)), #selector(moveToBeginningOfDocument(_:)),
             // Only exists as the one that selects.
             Selector(("moveParagraphBackward:")),
             // The Home key, which has nothing to scroll here. The End key is the same.
             #selector(scrollToBeginningOfDocument(_:)):
            move { $0.moveToEdge(isEnd: false, isSelecting: isSelecting) }
        case #selector(moveToEndOfLine(_:)), #selector(moveToRightEndOfLine(_:)),
             #selector(moveToEndOfParagraph(_:)), #selector(moveToEndOfDocument(_:)),
             Selector(("moveParagraphForward:")), #selector(scrollToEndOfDocument(_:)):
            move { $0.moveToEdge(isEnd: true, isSelecting: isSelecting) }
        case #selector(deleteBackward(_:)),
             #selector(deleteBackwardByDecomposingPreviousCharacter(_:)):
            edit { $0.delete() }
        case #selector(deleteForward(_:)): edit { $0.delete(isForward: true) }
        case #selector(deleteWordBackward(_:)): edit { $0.deleteWord(isForward: false) }
        case #selector(deleteWordForward(_:)): edit { $0.deleteWord(isForward: true) }
        case #selector(deleteToBeginningOfLine(_:)), #selector(deleteToBeginningOfParagraph(_:)):
            edit { $0.deleteToEdge(isEnd: false) }
        case #selector(deleteToEndOfLine(_:)), #selector(deleteToEndOfParagraph(_:)):
            edit { $0.deleteToEdge(isEnd: true) }
        case #selector(insertNewline(_:)), #selector(insertLineBreak(_:)),
             #selector(insertNewlineIgnoringFieldEditor(_:)):
            onSubmit()
        case #selector(insertTab(_:)): moveToPart(isForward: true)
        case #selector(insertBacktab(_:)): moveToPart(isForward: false)
        default: super.doCommand(by: selector)
        }
    }

    /// Goes to the next part of the function, or else to the next field.
    private func moveToPart(isForward: Bool) {
        var isInPart = false
        move { isInPart = $0.moveToPart(isForward: isForward) }
        guard !isInPart else { return }
        if isForward { window?.selectNextKeyView(self) } else { window?.selectPreviousKeyView(self) }
    }

    // MARK: Pasteboard

    @objc func copy(_ sender: Any?) {
        guard model.editor.hasSelection else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.editor.selectedText, forType: .string)
    }

    @objc func cut(_ sender: Any?) {
        guard model.editor.hasSelection else { return }
        copy(sender)
        edit { $0.delete() }
    }

    @objc func paste(_ sender: Any?) {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        insert(text)
    }

    @objc func delete(_ sender: Any?) { edit { $0.delete() } }

    override func selectAll(_ sender: Any?) { move { $0.selectAll() } }

    /// Reads several symbols at once, as plain text or LaTeX.
    private func insert(_ text: String) {
        let row = model.row(reading: text.trimmingCharacters(in: .newlines), isPasted: true)
        edit { $0.insert(row.atoms) }
    }

    // MARK: Accessibility

    override func accessibilityValue() -> Any? { model.text }

    /// For dictation and other ways to type.
    override func setAccessibilityValue(_ value: Any?) {
        guard let text = value as? String else { return }
        edit { editor in
            editor.selectAll()
            editor.insert(model.row(reading: text, isPasted: true).atoms)
        }
    }

    override func isAccessibilityFocused() -> Bool { isActive }

    override func setAccessibilityFocused(_ isFocused: Bool) {
        if isFocused { window?.makeFirstResponder(self) }
    }

    override func accessibilitySelectedText() -> String? { model.editor.selectedText }
}

extension MathFieldView: NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(copy(_:)), #selector(cut(_:)), #selector(delete(_:)): model.editor.hasSelection
        case #selector(paste(_:)): NSPasteboard.general.string(forType: .string) != nil
        case #selector(selectAll(_:)): !model.editor.root.atoms.isEmpty
        default: true
        }
    }
}

extension MathFieldView: MathKeyTarget {
    func type(_ key: MathKey) {
        unmarkText()
        switch key.action {
        case .symbol(let symbol):
            symbol.forEach { type($0) }
        case .surround(let opening, let closing):
            let template = model.row(reading: opening + closing).atoms
            edit { $0.insertTemplate(template) }
        case .exponent(let exponent, _):
            // What follows is typed, rather than in parentheses.
            if let character = exponent.first { type(character) }
        case .delete:
            edit { $0.delete() }
        }
    }

    func moveCursorToEnd() {
        model.edit { $0.moveToEdge(isEnd: true) }
        refresh()
    }
}

// MARK: - Input methods

extension MathFieldView: NSTextInputClient {
    private func string(_ value: Any) -> String {
        (value as? NSAttributedString)?.string ?? value as? String ?? ""
    }

    func insertText(_ value: Any, replacementRange: NSRange) {
        markedText = ""
        let text = string(value)
        if text.count == 1, let character = text.first { type(character) } else { insert(text) }
    }

    func setMarkedText(_ value: Any, selectedRange: NSRange, replacementRange: NSRange) {
        if markedText.isEmpty, model.editor.hasSelection { edit { $0.delete() } }
        markedText = string(value)
        refresh()
    }

    func unmarkText() {
        guard !markedText.isEmpty else { return }
        let text = markedText
        markedText = ""
        insert(text)
    }

    func hasMarkedText() -> Bool { !markedText.isEmpty }

    func markedRange() -> NSRange {
        markedText.isEmpty
            ? NSRange(location: NSNotFound, length: 0)
            : NSRange(location: 0, length: markedText.utf16.count)
    }

    /// Only the text being composed counts, as the rest isn't in one line.
    func selectedRange() -> NSRange { NSRange(location: markedText.utf16.count, length: 0) }

    func attributedSubstring(
        forProposedRange range: NSRange, actualRange: NSRangePointer?
    ) -> NSAttributedString? { nil }

    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }

    func characterIndex(for point: NSPoint) -> Int { NSNotFound }

    /// Next to the cursor, for the windows of input methods and the Character Viewer.
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        window?.convertToScreen(convert(indicator.frame, to: nil)) ?? .zero
    }
}

private extension MathBox {
    func rowLayout(at path: [MathPosition.Step]) -> MathRowLayout? { rowLayouts.first { $0.path == path } }
}

private extension MathRowLayout {
    /// From below letters like y to a little above capitals.
    func cursorFrame(at offset: Int) -> CGRect {
        CGRect(x: origin.x + cursorStops[offset], y: origin.y - 0.22 * em, width: 0, height: 0.97 * em)
    }

    /// - Parameter x: In the box, not relative to the row.
    func nearestStop(to x: CGFloat) -> Int {
        let distances = cursorStops.map { abs($0 + origin.x - x) }
        return distances.indices.min { distances[$0] < distances[$1] } ?? 0
    }
}

#Preview {
    @Previewable @State var text = "(x+1)/sqrt(x^2+1)"
    VStack(alignment: .leading) {
        MathField("Function", text: $text, prompt: "Enter an equation") {}
        Text(text)
    }
    .padding()
    .frame(width: 300)
}
