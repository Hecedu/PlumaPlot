//
//  NamePopover.swift
//  PlumaPlot
//

import SwiftUI

/// Names a saved place or Julia set, next to what was clicked for it. What is typed is saved right away.
struct NamePopover: ViewModifier {
    @Binding var isPresented: Bool
    /// Missing if there is nothing to name here.
    let place: SavedPlace?
    /// What an empty name goes back to.
    let oldName: String
    let actions: FractalLibraryActions
    /// Missing if it was only just saved.
    var onDelete: (() -> Void)?
    @Environment(\.isPlaceholder) private var isPlaceholder

    func body(content: Content) -> some View {
        content.popover(
            isPresented: isPlaceholder ? .constant(false) : $isPresented, arrowEdge: .bottom
        ) {
            if let place {
                NameEditor(
                    place: place, name: place.name, oldName: oldName, actions: actions, onDelete: onDelete
                ) { isPresented = false }
            }
        }
    }
}

private struct NameEditor: View {
    let place: SavedPlace
    @State var name: String
    let oldName: String
    let actions: FractalLibraryActions
    let onDelete: (() -> Void)?
    let onClose: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Name")
                    .accessibilityHidden(true)
                TextField("Name", text: $name, prompt: Text(oldName))
                    .borderedField(label: "Name")
                    .frame(width: 180)
                    .focused($isFocused)
                    .onSubmit(onClose)
            }
            if let onDelete {
                Button("Delete \(place.kind)", role: .destructive, action: onDelete)
                    .help(place.isJuliaSet ? "Delete it and the places in it" : "Delete \(place.name)")
            }
        }
        .padding(12)
        .onAppear { isFocused = true }
        .onChange(of: name) {
            actions.apply(.renamePlace(place.id, name.isBlankName ? oldName : name))
        }
    }
}
