//
//  PaletteGallery.swift
//  PlumaPlot
//

import SwiftUI

/// All palettes to pick, those that come with the app before one's own. Opens at the one in use.
struct PaletteGallery: View {
    let palettes: [FractalPalette]
    let actions: PaletteActions
    private var selected: FractalPalette { actions.explorer.palette }

    var body: some View {
        GalleryPages(
            items: palettes, rowCount: 3,
            firstIndex: palettes.firstIndex { $0.id == selected.id } ?? 0, followsFirstIndex: true
        ) { palette in
            let isSelected = selected.id == palette.id
            Button(palette.name) { actions.explorer.palette = palette }
                .buttonStyle(GalleryItemStyle(shape: .circle, isSelected: isSelected) { ring(of: palette) })
                // All of the name, if there is more than fits.
                .help(palette.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .contextMenu { menu(for: palette) }
                .accessibilityActions { menu(for: palette) }
        } accessory: {
            // One from a file may not be among one's own.
            if actions.library.custom.contains(where: { $0.id == selected.id }) {
                IconButton(title: "Edit Palette", systemImage: "pencil", help: "Change \(selected.name)") {
                    actions.edit(selected)
                }
            }
            IconButton(
                title: "New Palette", systemImage: "plus", help: "Make a palette from \(selected.name)"
            ) { actions.add() }
        }
    }

    /// The colors all the way around, as they repeat.
    private func ring(of palette: FractalPalette) -> some View {
        AngularGradient(
            colors: (palette.stops + palette.stops.prefix(1)).map { Color(hex: $0) },
            center: .center, angle: .degrees(-90)
        )
        .frame(width: 48, height: 48)
    }

    @ViewBuilder private func menu(for palette: FractalPalette) -> some View {
        if palette.isCustom { Button("Edit…") { actions.edit(palette) } }
        Button("Duplicate") { actions.duplicate(palette) }
        if palette.isCustom {
            Divider()
            Button("Delete", role: .destructive) { actions.delete(palette) }
        }
    }
}
