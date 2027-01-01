//
//  PaletteEditor.swift
//  PlumaPlot
//

import SwiftUI

/// The name and colors of one's own palette, to change. The picture and what is saved follow right away.
struct PaletteEditor: View {
    let palette: FractalPalette
    let actions: PaletteActions
    let window: WindowReference
    @State private var name: String
    /// The name to go back to when undoing what was typed, or if nothing is left of it.
    @State private var uneditedName: String
    @FocusState private var isNameFocused: Bool
    /// The color that the color panel is open for.
    @State private var chosen: (index: Int, session: Int)?

    init(palette: FractalPalette, actions: PaletteActions, window: WindowReference) {
        self.palette = palette
        self.actions = actions
        self.window = window
        _name = State(initialValue: palette.name)
        _uneditedName = State(initialValue: palette.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Name")
                    .accessibilityHidden(true)
                TextField("Name", text: $name, prompt: Text(uneditedName))
                    .borderedField(label: "Name")
                    .modifier(FieldOutline(isWrong: false))
                    .focused($isNameFocused)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 0) {
                    Text("Colors")
                    Spacer()
                    stepButton("Remove Last Color", systemImage: "minus", stops: palette.stops.dropLast())
                    stepButton("Add Color", systemImage: "plus", stops: palette.stopsWithAnother)
                }
                wells
            }
            Button("Delete Palette", role: .destructive) {
                registerName()
                actions.delete(palette)
            }
            .help("Delete \(palette.name)")
        }
        .onChange(of: name) {
            if !name.isBlankName { actions.apply(.rename(palette.id, name)) }
        }
        // Undone, or typed in another window.
        .onChange(of: palette.name) {
            guard name != palette.name else { return }
            name = palette.name
            uneditedName = palette.name
        }
        .onChange(of: isNameFocused) { if !isNameFocused { registerName() } }
        .onReceive(NotificationCenter.default.publisher(
            for: NSWindow.willCloseNotification, object: NSColorPanel.shared
        )) { _ in chosen = nil }
        .onDisappear {
            registerName()
            closePanel()
        }
    }

    /// Room for as many as there can be, so that they stay in place when there are more.
    private var wells: some View {
        HStack(spacing: 0) {
            ForEach(0..<FractalPalette.stopCounts.upperBound, id: \.self) { index in
                Group {
                    if palette.stops.indices.contains(index) { well(index) } else { Color.clear }
                }
                .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28, alignment: .leading)
            }
        }
    }

    private func well(_ index: Int) -> some View {
        let color = Color(hex: palette.stops[index]), isChosen = chosen?.index == index
        return Button("Color \(index + 1)") { choose(index) }
            .buttonStyle(WellStyle(color: color, isChosen: isChosen))
            .help("Change color \(index + 1)")
            // The style only shows the color.
            .accessibilityLabel("Color \(index + 1)")
            .accessibilityValue(NSColor(color).accessibilityName)
            .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func stepButton(_ title: String, systemImage: String, stops: [Int]) -> some View {
        IconButton(title: title, systemImage: systemImage, help: title) {
            registerName()
            // It would be for another color, or for none.
            closePanel()
            actions.perform(.recolor(palette.id, stops), named: title)
        }
        .disabled(!FractalPalette.stopCounts.contains(stops.count))
    }

    // MARK: Changes

    /// All choices in the color panel are one change, until it is opened again or something else changes
    /// the colors.
    private func choose(_ index: Int) {
        registerName()
        let (id, actions) = (palette.id, actions)
        var lastStops: [Int]?
        let session = ColorPanel.shared.open(with: Color(hex: palette.stops[index])) { color in
            guard var stops = actions.library.custom.first(where: { $0.id == id })?.stops,
                  stops.indices.contains(index) else { return }
            let isNewChange = stops != lastStops
            stops[index] = color.hex
            guard let reverse = actions.apply(.recolor(id, stops)) else { return }
            if isNewChange { actions.registerUndo(reverse, named: "Change Color") }
            lastStops = stops
        }
        chosen = (index, session)
    }

    private func closePanel() {
        if let chosen { ColorPanel.shared.close(chosen.session) }
        chosen = nil
    }

    /// Makes what was typed so far one change to undo, when leaving the field or before another change.
    private func registerName() {
        guard !name.isBlankName else {
            // Nothing is left of it.
            actions.apply(.rename(palette.id, uneditedName))
            name = uneditedName
            window.forgetTyping()
            return
        }
        guard name != uneditedName, actions.undoManager()?.isUndoingOrRedoing == false else { return }
        actions.registerUndo(.rename(palette.id, uneditedName), named: "Rename Palette")
        uneditedName = name
        window.forgetTyping()
    }
}

/// A color to change, marked while the color panel is open for it.
private struct WellStyle: ButtonStyle {
    let color: Color
    let isChosen: Bool
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        color
            .frame(width: 20, height: 20)
            .modifier(Tile(
                shape: .circle, isSelected: isChosen, isHovered: isHovered,
                isPressed: configuration.isPressed
            ))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
    }
}
