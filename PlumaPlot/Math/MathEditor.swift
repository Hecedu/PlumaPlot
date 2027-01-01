//
//  MathEditor.swift
//  PlumaPlot
//

/// A place between two symbols.
nonisolated struct MathPosition: Hashable, Sendable {
    /// One of the rows inside of a symbol.
    struct Step: Hashable, Sendable {
        let atom: Int
        let part: Int
    }

    /// Leads from the outermost row to the one it is in.
    var path: [Step] = []
    var offset = 0
}

/// Math with a cursor, and what the keys do to it.
nonisolated struct MathEditor: Equatable, Sendable {
    enum Direction {
        case left, right, up, down
    }

    private(set) var root: MathRow
    private(set) var cursor: MathPosition
    /// The other end of the selection.
    private(set) var anchor: MathPosition?
    /// The cursor after a word became a symbol. Parentheses that are typed next are part of the word.
    private var convertedPosition: MathPosition?
    private let vocabulary: MathVocabulary

    /// With the cursor at the end.
    init(_ root: MathRow = MathRow(), in vocabulary: MathVocabulary = .real) {
        self.root = root
        self.vocabulary = vocabulary
        cursor = MathPosition(offset: root.atoms.count)
    }

    var text: String { root.text(in: vocabulary) }
    var selectedText: String { selectedRow.text(in: vocabulary) }

    // MARK: Rows

    func row(at path: some Collection<MathPosition.Step>) -> MathRow {
        path.reduce(root) { $0.atoms[$1.atom].parts[$1.part] }
    }

    private var row: MathRow { row(at: cursor.path) }

    /// The symbol right after or before a position, unless it is at that end of its row.
    private func atom(next position: MathPosition, isForward: Bool) -> (index: Int, atom: MathAtom)? {
        let atoms = row(at: position.path).atoms
        let index = isForward ? position.offset : position.offset - 1
        return atoms.indices.contains(index) ? (index, atoms[index]) : nil
    }

    private mutating func change(_ path: [MathPosition.Step], _ change: (inout [MathAtom]) -> Void) {
        func apply(_ row: inout MathRow, _ path: ArraySlice<MathPosition.Step>) {
            guard let step = path.first else { change(&row.atoms); return }
            apply(&row.atoms[step.atom].parts[step.part], path.dropFirst())
        }
        apply(&root, path[...])
    }

    // MARK: Selection

    /// In the innermost row that has all of it.
    var selection: (path: [MathPosition.Step], range: Range<Int>) {
        guard let anchor else { return (cursor.path, cursor.offset..<cursor.offset) }
        let path = zip(cursor.path, anchor.path).prefix { $0 == $1 }.map(\.0)
        /// Both sides of the symbol that a position is inside of.
        func sides(_ position: MathPosition) -> (Int, Int) {
            guard position.path.count > path.count else { return (position.offset, position.offset) }
            let atom = position.path[path.count].atom
            return (atom, atom + 1)
        }
        let first = sides(cursor), second = sides(anchor)
        return (path, min(first.0, second.0)..<max(first.1, second.1))
    }

    var hasSelection: Bool { !selection.range.isEmpty }

    var selectedRow: MathRow {
        let (path, range) = selection
        return MathRow(Array(row(at: path).atoms[range]))
    }

    /// Positions that no longer exist, as the math changed, go to the end.
    mutating func select(from anchor: MathPosition?, to cursor: MathPosition) {
        convertedPosition = nil
        guard isValid(cursor), anchor.map(isValid) ?? true else {
            self.cursor = MathPosition(offset: root.atoms.count)
            self.anchor = nil
            return
        }
        self.cursor = cursor
        self.anchor = anchor == cursor ? nil : anchor
    }

    /// - Parameter isSelecting: Whether what is on the way is added to the selection, which otherwise ends.
    mutating func move(to position: MathPosition, isSelecting: Bool = false) {
        select(from: isSelecting ? anchor ?? cursor : nil, to: position)
    }

    mutating func selectAll() {
        select(from: MathPosition(), to: MathPosition(offset: root.atoms.count))
    }

    /// The number, name or symbol next to a position.
    mutating func selectWord(at position: MathPosition) {
        let atoms = row(at: position.path).atoms
        guard !atoms.isEmpty else { return }
        let index = min(position.offset, atoms.count - 1)
        var range = index..<index + 1
        for kind in [\MathAtom.isDigit, \.isLetter] where atoms[index][keyPath: kind] {
            let start = atoms[..<index].lastIndex { !$0[keyPath: kind] }.map { $0 + 1 } ?? 0
            range = start..<(atoms[index...].firstIndex { !$0[keyPath: kind] } ?? atoms.count)
        }
        select(
            from: MathPosition(path: position.path, offset: range.lowerBound),
            to: MathPosition(path: position.path, offset: range.upperBound)
        )
    }

    private func isValid(_ position: MathPosition) -> Bool {
        var row = root
        for step in position.path {
            guard row.atoms.indices.contains(step.atom),
                  row.atoms[step.atom].parts.indices.contains(step.part) else { return false }
            row = row.atoms[step.atom].parts[step.part]
        }
        return (0...row.atoms.count).contains(position.offset)
    }

    // MARK: Moving

    /// The place next to another one, which may be inside of a symbol, or outside of the one it is in.
    func position(next position: MathPosition, isForward: Bool) -> MathPosition? {
        var result = position
        if let (index, atom) = atom(next: position, isForward: isForward) {
            let partCount = atom.parts.count
            guard partCount > 0 else {
                result.offset += isForward ? 1 : -1
                return result
            }
            return edge(
                of: position.path + [.init(atom: index, part: isForward ? 0 : partCount - 1)],
                isEnd: !isForward
            )
        }
        guard let step = result.path.popLast() else { return nil }
        let part = step.part + (isForward ? 1 : -1)
        if row(at: result.path).atoms[step.atom].parts.indices.contains(part) {
            return edge(of: result.path + [.init(atom: step.atom, part: part)], isEnd: !isForward)
        }
        result.offset = isForward ? step.atom + 1 : step.atom
        return result
    }

    private func edge(of path: [MathPosition.Step], isEnd: Bool) -> MathPosition {
        MathPosition(path: path, offset: isEnd ? row(at: path).atoms.count : 0)
    }

    /// The place in another part above or below, if there is one.
    ///
    /// - Parameter nearest: The place in a row that is closest to a position.
    private func position(
        isAbove: Bool, from position: MathPosition, nearest: ([MathPosition.Step], MathPosition) -> Int
    ) -> MathPosition? {
        let atoms = row(at: position.path).atoms
        // Next to a fraction or an exponent. The one before the cursor comes first.
        for index in [position.offset - 1, position.offset] where atoms.indices.contains(index) {
            let isEnd = index < position.offset
            switch atoms[index] {
            case .fraction:
                return edge(of: position.path + [.init(atom: index, part: isAbove ? 0 : 1)], isEnd: isEnd)
            case .exponent where isAbove:
                return edge(of: position.path + [.init(atom: index, part: 0)], isEnd: isEnd)
            default: break
            }
        }
        // Inside of one.
        var path = position.path
        while let step = path.popLast() {
            switch row(at: path).atoms[step.atom] {
            case .fraction where step.part == (isAbove ? 1 : 0):
                let other = path + [.init(atom: step.atom, part: 1 - step.part)]
                return MathPosition(path: other, offset: nearest(other, position))
            case .exponent where !isAbove:
                let isStart = position.path.count == path.count + 1 && position.offset == 0
                    && !atoms.isEmpty
                return MathPosition(path: path, offset: isStart ? step.atom : step.atom + 1)
            default: break
            }
        }
        return nil
    }

    /// - Parameter nearest: The place in a row that is closest to a position, as they are drawn.
    mutating func move(
        _ direction: Direction, isSelecting: Bool = false,
        nearest: ([MathPosition.Step], MathPosition) -> Int = { _, _ in 0 }
    ) {
        if isSelecting {
            move(to: extended(direction), isSelecting: true)
            return
        }
        let (path, range) = selection
        let target: MathPosition? = switch direction {
        case .left where !range.isEmpty: MathPosition(path: path, offset: range.lowerBound)
        case .right where !range.isEmpty: MathPosition(path: path, offset: range.upperBound)
        case .left, .right: position(next: cursor, isForward: direction == .right)
        case .up, .down: position(isAbove: direction == .up, from: cursor, nearest: nearest)
            ?? edge(of: [], isEnd: direction == .down)
        }
        move(to: target ?? cursor)
    }

    /// Goes past whole symbols, as a selection can't have a piece of one.
    private func extended(_ direction: Direction) -> MathPosition {
        var position = cursor
        switch direction {
        case .left where position.offset > 0: position.offset -= 1
        case .right where position.offset < row.atoms.count: position.offset += 1
        case .left, .right:
            guard let step = position.path.popLast() else { return cursor }
            position.offset = direction == .left ? step.atom : step.atom + 1
        case .up, .down: return edge(of: [], isEnd: direction == .down)
        }
        return position
    }

    mutating func moveToEdge(isEnd: Bool, isSelecting: Bool = false) {
        move(to: edge(of: [], isEnd: isEnd), isSelecting: isSelecting)
    }

    mutating func moveByWord(isForward: Bool, isSelecting: Bool = false) {
        var position = cursor
        let step = isForward ? 1 : -1
        func next() -> MathAtom? { atom(next: position, isForward: isForward)?.atom }
        func skip(while matches: (MathAtom) -> Bool) {
            while let atom = next(), matches(atom) { position.offset += step }
        }
        skip(while: \.isSpace)
        if let atom = next() {
            position.offset += step
            if atom.isLetter || atom.isDigit { skip { $0.isLetter || $0.isDigit } }
        } else if position == cursor {
            move(isForward ? .right : .left, isSelecting: isSelecting)
            return
        }
        move(to: position, isSelecting: isSelecting)
    }

    /// Goes to the next part, or out of the last one. Returns false if it isn't in one.
    mutating func moveToPart(isForward: Bool) -> Bool {
        guard !cursor.path.isEmpty else { return false }
        let edge = edge(of: cursor.path, isEnd: isForward)
        guard let target = position(next: edge, isForward: isForward) else { return false }
        move(to: target)
        return true
    }

    private var isAtEnd: Bool { !hasSelection && cursor.offset == row.atoms.count }

    /// The innermost symbol the cursor is in.
    private var enclosing: MathAtom? {
        guard let step = cursor.path.last else { return nil }
        return row(at: cursor.path.dropLast()).atoms[step.atom]
    }

    /// Goes after the symbol the cursor is in.
    private mutating func leave() {
        guard let step = cursor.path.last else { return }
        move(to: MathPosition(path: cursor.path.dropLast(), offset: step.atom + 1))
    }

    private mutating func leaveAtEnd(while canLeave: (MathAtom) -> Bool = { _ in true }) {
        while isAtEnd, !row.atoms.isEmpty, let enclosing, canLeave(enclosing) { leave() }
    }

    // MARK: Typing

    /// Types a character the way it looks best. Returns false if there is nothing it could do.
    @discardableResult mutating func type(_ character: Character) -> Bool {
        let wasConverted = convertedPosition == cursor
        convertedPosition = nil
        switch character {
        case "/", "÷": insertFraction()
        case "^": insertExponent()
        case "²", "³": insertExponent([.symbol(character == "²" ? "2" : "3")])
        case "√", "∛": insertTemplate([.root(character == "√" ? .square : .cube, MathRow())])
        case "(" where wasConverted: break
        case "(": insertTemplate([.fenced(.parentheses, MathRow())])
        case ")": return closeParentheses()
        case "|":
            if case .fenced(.bars, _) = enclosing, isAtEnd, row.atoms.endsWithValue {
                leave()
            } else {
                insertTemplate([.fenced(.bars, MathRow())])
            }
        case "=", "<", ">", "≤", "≥":
            // The first half may have been typed inside of a part that it left.
            if character == "=", !hasSelection, let (index, atom) = atom(next: cursor, isForward: false),
               let sign: Character = ["<": "≤", ">": "≥"][atom.symbol ?? " "] {
                change(cursor.path) { $0[index] = .symbol(sign) }
            } else {
                leaveAtEnd()
                insert([.symbol(character)])
            }
        case ",":
            leaveAtEnd { if case .fenced = $0 { false } else { true } }
            insert([.symbol(character)])
        case " ":
            if isAtEnd, !row.atoms.isEmpty, leavesWithSpace { leave() } else { insert([.symbol(" ")]) }
        default:
            // Knows all other ways to write the signs.
            insert(MathRow(reading: String(character), in: vocabulary).atoms)
        }
        return true
    }

    /// The top of a fraction and brackets may have spaces, as something else ends them.
    private var leavesWithSpace: Bool {
        switch enclosing {
        case .exponent, .root, .fenced(.overline, _): true
        case .fraction: cursor.path.last?.part == 1
        default: false
        }
    }

    /// Replaces a word that was just completed by its symbol. Returns false if there is none.
    mutating func convertWord() -> Bool {
        guard !hasSelection else { return false }
        let atoms = row.atoms, end = cursor.offset
        let typed = atoms.string(in: atoms.word(before: end)).lowercased()
        let letters = vocabulary.typedLetters.mapValues(MathAtom.symbol)
        guard let (word, atom) = MathAtom.named.merging(letters, uniquingKeysWith: { $1 }).first(where: { word, atom in
            typed.hasSuffix(word) && (atom.parts.isEmpty || vocabulary.contains(word))
        }) else { return false }
        let start = end - word.count
        change(cursor.path) { $0.replaceSubrange(start..<end, with: [atom]) }
        if atom.parts.isEmpty {
            cursor.offset = start + 1
        } else {
            cursor = MathPosition(path: cursor.path + [.init(atom: start, part: 0)])
            convertedPosition = cursor
        }
        return true
    }

    /// Takes the place of the selection. The cursor goes after it.
    mutating func insert(_ atoms: [MathAtom]) {
        let (path, range) = selection
        change(path) { $0.replaceSubrange(range, with: atoms) }
        move(to: MathPosition(path: path, offset: range.lowerBound + atoms.count))
    }

    /// Fills the first empty part with what is selected, or else puts the cursor there.
    mutating func insertTemplate(_ template: [MathAtom]) {
        let (path, range) = selection
        let content = selectedRow
        guard let index = template.firstIndex(where: { $0.parts.contains(MathRow()) }),
              let part = template[index].parts.firstIndex(of: MathRow())
        else {
            insert(template)
            return
        }
        var atoms = template
        atoms[index].parts[part] = content
        insert(atoms)
        if content.atoms.isEmpty {
            move(to: MathPosition(path: path + [.init(atom: range.lowerBound + index, part: part)]))
        }
    }

    /// Divides what is selected, or the product before the cursor.
    private mutating func insertFraction() {
        if !hasSelection {
            let start = row.atoms.termStart(before: cursor.offset, in: vocabulary)
            select(from: MathPosition(path: cursor.path, offset: start), to: cursor)
        }
        let (path, range) = selection
        let top = selectedRow.trimmed.withoutParentheses
        insert([.fraction(top, MathRow())])
        let step = MathPosition.Step(atom: range.lowerBound, part: top.atoms.isEmpty ? 0 : 1)
        move(to: MathPosition(path: path + [step]))
    }

    /// Goes after what is selected, in parentheses if it needs them, or after the cursor.
    ///
    /// - Parameter content: Empty to type it.
    private mutating func insertExponent(_ content: [MathAtom] = []) {
        if hasSelection {
            let row = selectedRow
            insert(row.isSingleFactor ? row.atoms : [.fenced(.parentheses, row)])
        } else if let (index, atom) = atom(next: cursor, isForward: false) {
            switch atom {
            case .exponent(let row):
                // Two next to each other would mean the same, but be hard to read.
                cursor = MathPosition(
                    path: cursor.path + [.init(atom: index, part: 0)], offset: row.atoms.count
                )
                if !content.isEmpty {
                    insertExponent(content)
                    leave()
                }
                return
            case .fraction:
                change(cursor.path) { $0[index] = .fenced(.parentheses, MathRow([atom])) }
            default: break
            }
        }
        let step = MathPosition.Step(atom: cursor.offset, part: 0)
        insert([.exponent(MathRow(content))])
        if content.isEmpty { move(to: MathPosition(path: cursor.path + [step])) }
    }

    /// Goes out of the brackets the cursor is in. What is after it in them comes along, as the
    /// parentheses were closed before that.
    private mutating func closeParentheses() -> Bool {
        move(to: cursor)
        let depth = cursor.path.indices.last { index in
            switch row(at: cursor.path[..<index]).atoms[cursor.path[index].atom] {
            case .fenced, .root: true
            default: false
            }
        }
        if let depth {
            let parent = Array(cursor.path[..<depth]), atom = cursor.path[depth].atom
            if depth == cursor.path.count - 1, case .fenced(.parentheses, let content) = enclosing {
                let end = cursor.offset
                change(parent) { atoms in
                    atoms[atom] = .fenced(.parentheses, MathRow(Array(content.atoms[..<end])))
                    atoms.insert(contentsOf: content.atoms[end...], at: atom + 1)
                }
            }
            move(to: MathPosition(path: parent, offset: atom + 1))
            return true
        }
        // The opening one was typed before what goes inside.
        let atoms = row.atoms, end = cursor.offset
        guard let start = atoms[..<end].lastIndex(of: .fenced(.parentheses, MathRow())) else { return false }
        let content = MathRow(Array(atoms[(start + 1)..<end]))
        change(cursor.path) { $0.replaceSubrange(start..<end, with: [.fenced(.parentheses, content)]) }
        cursor.offset = start + 1
        return true
    }

    // MARK: Deleting

    /// Deletes what is selected, or the symbol next to the cursor. Goes into symbols that have
    /// something inside, and takes them apart at the edge of a part.
    mutating func delete(isForward: Bool = false) {
        convertedPosition = nil
        guard !hasSelection else { insert([]); return }
        move(to: cursor)
        guard let (index, atom) = atom(next: cursor, isForward: isForward) else { takeApart(); return }
        if atom.parts.contains(where: { !$0.atoms.isEmpty }) {
            move(isForward ? .right : .left)
        } else {
            change(cursor.path) { $0.remove(at: index) }
            cursor.offset = index
        }
    }

    /// Replaces the symbol the cursor is in by what is inside of it.
    private mutating func takeApart() {
        guard let step = cursor.path.last, let parts = enclosing?.parts else { return }
        let path = Array(cursor.path.dropLast())
        change(path) { $0.replaceSubrange(step.atom...step.atom, with: parts.flatMap(\.atoms)) }
        let before = parts[..<step.part].map(\.atoms.count).reduce(0, +)
        cursor = MathPosition(path: path, offset: step.atom + before + cursor.offset)
    }

    mutating func deleteWord(isForward: Bool) {
        if !hasSelection {
            // The rest is the same as for a single symbol.
            guard atom(next: cursor, isForward: isForward)?.atom.parts.isEmpty == true else {
                delete(isForward: isForward)
                return
            }
            moveByWord(isForward: isForward, isSelecting: true)
        }
        delete()
    }

    /// Within the part the cursor is in.
    mutating func deleteToEdge(isEnd: Bool) {
        if !hasSelection { select(from: cursor, to: edge(of: cursor.path, isEnd: isEnd)) }
        if hasSelection { delete() } else { delete(isForward: isEnd) }
    }
}

// MARK: - Descriptions

nonisolated extension MathEditor {
    /// What VoiceOver says after moving the cursor from another place: the part it went into or out of,
    /// or the symbol it went past.
    func description(movedFrom old: MathPosition) -> String? {
        guard !hasSelection else { return "\(selectedText) selected" }
        guard isValid(old), old != cursor else { return nil }
        if cursor.path != old.path {
            if let step = cursor.path.last, let enclosing, cursor.path.count >= old.path.count {
                let name = enclosing.partName(step.part)
                return row.atoms.isEmpty ? "\(name), empty" : name
            }
            let step = old.path[cursor.path.count]
            let name = row.atoms.indices.contains(step.atom) ? row.atoms[step.atom].name : ""
            return cursor.offset > step.atom ? "After \(name)" : "Before \(name)"
        }
        let range = min(old.offset, cursor.offset)..<max(old.offset, cursor.offset)
        let passed = MathRow(Array(row.atoms[range]))
        return passed.atoms.count == 1 && passed.atoms[0].isSpace ? "space" : passed.text(in: vocabulary)
    }
}

private nonisolated extension MathAtom {
    var name: String {
        switch self {
        case .symbol(let symbol): String(symbol)
        case .fraction: "fraction"
        case .exponent: "exponent"
        case .root(.square, _): "square root"
        case .root(.cube, _): "cube root"
        case .fenced(.parentheses, _): "parentheses"
        case .fenced(.bars, _): "absolute value"
        case .fenced(.overline, _): "conjugate"
        case .fenced(.floor, _), .fenced(.ceiling, _): "brackets"
        }
    }

    func partName(_ part: Int) -> String {
        if case .fraction = self { part == 0 ? "numerator" : "denominator" } else { name }
    }
}
