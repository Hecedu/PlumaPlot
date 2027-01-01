//
//  FractalSidebar.swift
//  PlumaPlot
//

import SwiftUI

/// A page at a time, so that each fits without scrolling in most windows: which formula to explore and
/// places to visit in it, or the fields of one's own. The same for the Julia set, and its point. The colors
/// and detail.
struct FractalSidebar<Buttons: View>: View {
    @Binding var explorer: FractalExplorer
    let largePictureSize: CGSize
    var paletteLibrary = PaletteLibrary.shared
    var fractalLibrary = FractalLibrary.shared
    /// Brings the sidebar into view, as something in it was undone or redone.
    var onReveal: () -> Void = {}
    /// Go at the bottom.
    @ViewBuilder let buttons: Buttons
    @State private var windowReference = WindowReference()
    /// Of the formula.
    @FocusState private var focusedField: SavedFormulaEditor.Field?

    var body: some View {
        VStack(spacing: 0) {
            TitleBarBorder()
            pagePicker
                .padding(12)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch explorer.sidebarPage {
                    case .formula: formulaPage
                    case .juliaSet: juliaPage
                    case .style: stylePage
                    }
                }
                .padding(12)
            }
            // Each starts at its top.
            .id(explorer.sidebarPage)
            Divider()
            HStack {
                buttons
                Spacer()
                if explorer.sidebarPage == .formula, editedFormula != nil {
                    NaturalInputButton(subject: "formulas")
                }
            }
            .padding(12)
        }
        .background { WindowReader(reference: windowReference) }
        .keepsFocusWithNaturalInput($focusedField, in: windowReference, isMath: \.isMath)
    }

    private func section(
        _ title: String, note: String? = nil, @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let note {
                    Text(note)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.note)
                }
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Pages

    private var pagePicker: some View {
        Picker("Page", selection: $explorer.sidebarPage) {
            Text("Formula").tag(FractalExplorer.SidebarPage.formula)
            Text("Julia Set").tag(FractalExplorer.SidebarPage.juliaSet)
            Text("Style").tag(FractalExplorer.SidebarPage.style)
        }
        .segmentedPicker()
        .buttonSizing(.flexible)
        .labelsHidden()
        // Liquid Glass needs 2 points more than the narrowest sidebar has, which would make the pages wider.
        .frame(minWidth: 0, maxWidth: .infinity)
    }

    @ViewBuilder private var formulaPage: some View {
        if let editedFormula {
            editor("Custom Formula", backTo: "Formulas") {
                explorer.isFormulaEdited = false
            } fields: {
                SavedFormulaEditor(
                    formula: editedFormula, actions: fractalLibraryActions,
                    window: windowReference, focusedField: $focusedField
                )
                .id(editedFormula.id)
            }
        } else {
            formulaPicker
        }
    }

    @ViewBuilder private var juliaPage: some View {
        juliaPicker
        section("Julia Set Point", note: "c in the formula") {
            JuliaPointFields(explorer: $explorer, largePictureSize: largePictureSize)
        }
    }

    @ViewBuilder private var stylePage: some View {
        colors
        section("Detail", note: stepsNote) { detail }
    }

    // MARK: Sections

    private var formulaPicker: some View {
        let formula = explorer.formula
        return picker("Formula Gallery", tab: $explorer.formulaTab, sets: "Formulas") {
            // Of either tab.
            FormulaView(syntax: formula.syntax, text: formula.text)
                .accessibilityElement()
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel(formula.text)
                // The same for all formulas, so that nothing below moves.
                .frame(height: 28)
        } sets: {
            FormulaGallery(actions: fractalLibraryActions)
                .accessibilityGroup("Formulas")
        } places: {
            PlaceGallery(
                places: fractalLibraryActions.places, actions: fractalLibraryActions,
                saving: PlaceGallery.Saving(
                    title: "Save Place", isPossible: fractalLibraryActions.canSavePlace,
                    help: explorer.isJuliaLarge
                        ? "Explore the \(formula.nameInSentences) in the large picture to save a place in it"
                        : "Move or zoom the picture to save another place",
                    action: fractalLibraryActions.savePlace
                )
            ) {
                explorer.isShowing($0, in: largePictureSize)
            }
            // Each formula has pages of its own.
            .id(formula.id)
            .accessibilityGroup("Places in the \(formula.nameInSentences)")
        }
    }

    private var juliaPicker: some View {
        picker("Julia Set Gallery", tab: $explorer.juliaTab, sets: "Julia Sets") {
            EmptyView()
        } sets: {
            PlaceGallery(
                places: fractalLibraryActions.juliaSets, rowCount: 1,
                emptyMessage: "Julia sets that you save are here.", actions: fractalLibraryActions,
                saving: PlaceGallery.Saving(
                    title: "Save Julia Set", isPossible: fractalLibraryActions.canSaveJuliaSet,
                    help: "Move the point to save another Julia set",
                    action: fractalLibraryActions.saveJuliaSet
                ),
                isShown: explorer.isUsingJuliaSet
            )
            .id(explorer.formula.id)
            .accessibilityGroup("Julia Sets")
        } places: {
            JuliaPlaceGallery(actions: fractalLibraryActions)
                .accessibilityGroup("Places in This Julia Set")
        }
    }

    /// Two galleries of the same height, one at a time, below what belongs to both.
    private func picker(
        _ title: String, tab: Binding<FractalExplorer.PickerTab>, sets setsTitle: String,
        @ViewBuilder header: () -> some View,
        @ViewBuilder sets: () -> some View, @ViewBuilder places: () -> some View
    ) -> some View {
        VStack(spacing: 12) {
            Picker(title, selection: tab) {
                Text(setsTitle).tag(FractalExplorer.PickerTab.sets)
                Text("Places").tag(FractalExplorer.PickerTab.places)
            }
            .segmentedPicker()
            .buttonSizing(.flexible)
            .labelsHidden()
            header()
            switch tab.wrappedValue {
            case .sets: sets()
            case .places: places()
            }
        }
    }

    /// The saved one whose fields take the place of the picker.
    private var editedFormula: SavedFormula? {
        explorer.isFormulaEdited ? fractalLibrary.savedFormula(explorer.formula.id) : nil
    }

    /// The fields for one of one's own, in place of all there are to pick.
    private func editor(
        _ title: String, backTo list: String, onClose: @escaping () -> Void,
        @ViewBuilder fields: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onClose) {
                Label(list, systemImage: "chevron.backward")
                    .frame(minHeight: 28)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .help("Go back to all \(list.lowercased())")
            section(title, content: fields)
        }
    }

    private var fractalLibraryActions: FractalLibraryActions {
        FractalLibraryActions(
            library: fractalLibrary, explorer: $explorer, largePictureSize: largePictureSize,
            undoManager: { windowReference.undoManager }, onReveal: onReveal
        )
    }

    @ViewBuilder private var colors: some View {
        if let palette = paletteLibrary.custom.first(where: { $0.id == explorer.editedPaletteID }) {
            editor("Custom Palette", backTo: "Colors") {
                explorer.editedPaletteID = nil
            } fields: {
                PaletteEditor(palette: palette, actions: paletteActions, window: windowReference)
                    .id(palette.id)
            }
        } else {
            section("Colors", note: explorer.palette.name) {
                PaletteGallery(palettes: paletteLibrary.all, actions: paletteActions)
                    .accessibilityGroup("Colors")
            }
        }
    }

    private var paletteActions: PaletteActions {
        PaletteActions(
            library: paletteLibrary, explorer: $explorer, undoManager: { windowReference.undoManager },
            onReveal: onReveal
        )
    }

    private var stepsNote: String {
        "\(explorer.steps(for: explorer.viewport(in: largePictureSize)).formatted()) steps"
    }

    private var detail: some View {
        Slider(value: $explorer.detail, in: FractalExplorer.detailRange) {
            Text("Detail")
        } minimumValueLabel: {
            Text("Faster").foregroundStyle(.note)
        } maximumValueLabel: {
            Text("Finer").foregroundStyle(.note)
        }
        .labelsHidden()
        .font(.callout)
        .help("More steps show finer detail along the edge of the set, but take longer")
    }
}

extension ShapeStyle where Self == Color {
    /// For small text. `secondary` has less than the contrast of 4.5 to 1 that it should have.
    static var note: Color { .primary.opacity(0.75) }
}

#Preview {
    @Previewable @State var explorer = FractalExplorer()
    FractalSidebar(explorer: $explorer, largePictureSize: CGSize(width: 800, height: 600)) {}
        .frame(width: 300, height: 700)
}
