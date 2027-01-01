//
//  FractalGalleries.swift
//  PlumaPlot
//

import SwiftUI

/// The famous formulas to pick, and one's own. Opens at the one in use.
struct FormulaGallery: View {
    let actions: FractalLibraryActions
    private var explorer: FractalExplorer { actions.explorer }

    /// Those of a file are last, until they are added to one's own.
    private var formulas: [FractalFormula] {
        FractalFormula.famous + actions.library.fractalFormulas
            + explorer.fileFormulas.filter { !actions.library.hasFormula($0.id) }
    }

    var body: some View {
        let formulas = formulas, shown = explorer.formula
        GalleryPages(
            items: formulas, rowCount: 2, firstIndex: formulas.firstIndex { $0.id == shown.id } ?? 0,
            followsFirstIndex: true
        ) { formula in
            let isShown = shown.id == formula.id
            Button(formula.name) { actions.open(formula.id) }
                .buttonStyle(GalleryItemStyle(shape: .rect(cornerRadius: 8), isSelected: isShown) {
                    PlacePicture(place: .whole(FractalSet(rule: formula.rule)), palette: explorer.palette)
                })
                .help(formula.saved == nil ? formula.text : "\(formula.name): \(formula.text)")
                .accessibilityAddTraits(isShown ? .isSelected : [])
                .contextMenu { menu(for: formula) }
                .accessibilityActions { menu(for: formula) }
        } accessory: {
            if let formula = actions.library.savedFormula(shown.id) {
                IconButton(title: "Edit Formula", systemImage: "pencil", help: "Change \(shown.name)") {
                    actions.edit(formula.id)
                }
            }
            IconButton(
                title: "New Formula", systemImage: "plus",
                help: actions.isFormulaKept
                    ? "Make a formula from \(shown.name)" : "Add \(shown.name) to your formulas"
            ) { actions.addFormula() }
        }
    }

    @ViewBuilder private func menu(for formula: FractalFormula) -> some View {
        if let formula = actions.library.savedFormula(formula.id) {
            Button("Edit…") { actions.edit(formula.id) }
            Divider()
            Button("Delete", role: .destructive) { actions.deleteFormula(formula.id) }
        }
    }
}

/// Places in the Julia set that is shown, large or small, and those that were saved. The others are looked
/// for each time it changes.
struct JuliaPlaceGallery: View {
    let actions: FractalLibraryActions
    /// Empty until they are found the first time.
    @State private var places: [FractalPlace] = []
    @State private var searchCount = 0
    @State private var namedID: SavedPlace.ID?
    private var explorer: FractalExplorer { actions.explorer }

    var body: some View {
        // The last ones stay until there are new ones, but are for another point c.
        let isCurrent = places.first.map(explorer.isUsingJuliaSet) ?? true
        let saved = actions.juliaPlaces
        // One that was found and then saved is only there with its name.
        let found = (places.isEmpty ? [.whole(explorer.juliaSet)] : places).filter { place in
            place.part == nil || !saved.contains { $0.part == place.part }
        }
        PlaceGallery(
            places: found + saved, rowCount: 1, actions: actions,
            saving: PlaceGallery.Saving(
                title: "Save Place", isPossible: actions.canSaveJuliaPlace,
                help: explorer.isJuliaLarge
                    ? "Move or zoom the picture to save another place"
                    : "Explore the Julia set in the large picture to save a place in it",
                action: actions.saveJuliaPlace
            ),
            onNaming: { namedID = $0 }
        ) {
            explorer.isShowing($0, in: actions.largePictureSize)
        }
        // Starts at the first page, or the one with the place that is shown.
        .id(searchCount)
        .disabled(!isCurrent)
        .opacity(isCurrent ? 1 : 0.5)
        // Without flickering if it is quick.
        .animation(isCurrent ? nil : .easeOut(duration: 0.2).delay(0.3), value: isCurrent)
        .task(id: explorer.juliaSet, priority: .medium) { await search() }
    }

    private func search() async {
        // The point is still being dragged.
        while NSEvent.pressedMouseButtons != 0 {
            do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
        }
        let set = explorer.juliaSet
        let found = await JuliaPlaceFinder.places(in: set)
        guard !Task.isCancelled else { return }
        places = [.whole(set)] + found
        // A new gallery would close the popover, which is there right after saving from the menu bar.
        // It is closed if that was undone.
        if actions.library.savedPlace(namedID) == nil { searchCount += 1 }
    }
}

/// Places or sets to pick, a page at a time, and a button to save another. Opens at the one that is shown.
struct PlaceGallery: View {
    /// What the button does.
    struct Saving {
        let title: String
        let isPossible: Bool
        /// How to get to something that can be saved.
        let help: String
        /// Returns what was saved.
        let action: () -> SavedPlace.ID?
    }

    let places: [FractalPlace]
    var rowCount = 2
    /// Shown if there are none.
    var emptyMessage = ""
    let actions: FractalLibraryActions
    let saving: Saving
    /// Called with what is being named, and with nothing when that ends.
    var onNaming: (SavedPlace.ID?) -> Void = { _ in }
    let isShown: (FractalPlace) -> Bool
    /// What is being named, and next to what.
    @State private var naming: Naming?
    /// Why nothing can be saved in a formula that came with a file.
    private static let addingHelp = "Add this formula to yours first, with the button below the formulas"

    private struct Naming: Equatable {
        enum Source { case saving, pencil, menu }
        let id: SavedPlace.ID
        let source: Source
        /// Before it was changed.
        let oldName: String
    }

    var body: some View {
        let shownSavedID = places.first { $0.savedID != nil && isShown($0) }?.savedID
        GalleryPages(
            items: places, rowCount: rowCount, firstIndex: places.firstIndex(where: isShown) ?? 0,
            revealedID: naming?.id, emptyMessage: emptyMessage
        ) { place in
            let isShown = isShown(place)
            Button(place.name) { actions.explorer.visit(place, in: actions.largePictureSize) }
                .buttonStyle(GalleryItemStyle(shape: .rect(cornerRadius: 8), isSelected: isShown) {
                    PlacePicture(place: place, palette: actions.explorer.palette)
                })
                // All of it, if there is more than fits.
                .help(place.explanation ?? place.name)
                .accessibilityLabel(place.explanation ?? place.name)
                .accessibilityAddTraits(isShown ? .isSelected : [])
                .contextMenu { menu(for: place) }
                .accessibilityActions { menu(for: place) }
                .modifier(namePopover(from: .menu, for: place.savedID))
        } accessory: {
            if let shownSavedID {
                IconButton(title: "Edit Name", systemImage: "pencil", help: "Rename or delete") {
                    startNaming(shownSavedID, from: .pencil)
                }
                .modifier(namePopover(from: .pencil, for: shownSavedID))
            }
            IconButton(
                title: saving.title, systemImage: "plus",
                help: saving.isPossible
                    ? saving.title : actions.isFormulaKept ? saving.help : Self.addingHelp
            ) {
                if let id = saving.action() { startNaming(id, from: .saving) }
            }
            .disabled(!saving.isPossible)
            // Outside of what is disabled, which the button is once there is nothing more to save.
            .modifier(namePopover(from: .saving, for: naming?.id))
        }
        .onChange(of: naming) { old, new in
            if let old { registerName(old) }
            if new == nil { onNaming(nil) }
        }
        .onChange(of: actions.explorer.placeToNameID, initial: true) { nameRequestedPlace() }
    }

    // MARK: Naming

    private func startNaming(_ id: SavedPlace.ID, from source: Naming.Source) {
        guard let place = actions.library.savedPlace(id) else { return }
        naming = Naming(id: id, source: source, oldName: place.name)
        onNaming(id)
    }

    /// Only one of the galleries has it.
    private func nameRequestedPlace() {
        guard let id = actions.explorer.placeToNameID, places.contains(where: { $0.savedID == id })
        else { return }
        actions.explorer.placeToNameID = nil
        startNaming(id, from: .saving)
    }

    /// Makes what was typed one change to undo. Right after saving, it is part of that one.
    private func registerName(_ naming: Naming) {
        guard naming.source != .saving, let place = actions.library.savedPlace(naming.id),
              place.name != naming.oldName else { return }
        actions.registerUndo(.renamePlace(place.id, naming.oldName), named: "Rename \(place.kind)")
    }

    @ViewBuilder private func menu(for place: FractalPlace) -> some View {
        if let id = place.savedID {
            Button("Rename…") { startNaming(id, from: .menu) }
            Divider()
            Button("Delete", role: .destructive) { actions.deletePlace(id) }
        }
    }

    private func namePopover(from source: Naming.Source, for id: SavedPlace.ID?) -> NamePopover {
        let place = actions.library.savedPlace(id)
        let isPresented = place != nil && naming?.id == id && naming?.source == source
        return NamePopover(
            isPresented: Binding { isPresented } set: { if !$0, isPresented { naming = nil } },
            place: place, oldName: naming?.oldName ?? "", actions: actions,
            onDelete: source == .saving ? nil : {
                guard let id else { return }
                if let naming { registerName(naming) }
                actions.deletePlace(id)
                naming = nil
            }
        )
    }
}

/// Thumbnails, a page at a time. Slide with two fingers or use the buttons to turn the page.
struct GalleryPages<Item: Identifiable, Thumbnail: View, Accessory: View>: View {
    let items: [Item]
    let rowCount: Int
    let firstIndex: Int
    let followsFirstIndex: Bool
    let revealedID: Item.ID?
    let emptyMessage: String
    @ViewBuilder let thumbnail: (Item) -> Thumbnail
    /// Buttons that go next to those for the pages, on the right.
    @ViewBuilder let accessory: Accessory
    @State private var page: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Around the gallery in the sidebar.
    private static var margin: Double { 12 }
    private static var columnCount: Int { 3 }

    /// - Parameters:
    ///   - firstIndex: Which item to open at.
    ///   - followsFirstIndex: Whether to go to that item's page when it is another one.
    ///   - revealedID: Goes to the page of this item when it is another one, or in another place.
    ///   - emptyMessage: Takes the place of a row of thumbnails if there are none.
    init(
        items: [Item], rowCount: Int, firstIndex: Int, followsFirstIndex: Bool = false,
        revealedID: Item.ID? = nil, emptyMessage: String = "",
        @ViewBuilder thumbnail: @escaping (Item) -> Thumbnail, @ViewBuilder accessory: () -> Accessory
    ) {
        self.items = items
        self.rowCount = rowCount
        self.firstIndex = firstIndex
        self.followsFirstIndex = followsFirstIndex
        self.revealedID = revealedID
        self.emptyMessage = emptyMessage
        self.thumbnail = thumbnail
        self.accessory = accessory()
        _page = State(initialValue: firstIndex / (rowCount * Self.columnCount))
    }

    private var pageSize: Int { rowCount * Self.columnCount }
    private var pageCount: Int { max(1, (items.count + pageSize - 1) / pageSize) }

    var body: some View {
        VStack(spacing: 6) {
            if items.isEmpty { emptyRow } else { pages }
            // They still take up space when there is only one page, and the accessory stays.
            pageButtons
                .opacity(pageCount > 1 ? 1 : 0)
                .accessibilityHidden(pageCount == 1)
                .overlay(alignment: .trailing) {
                    HStack(spacing: 0) { accessory }
                }
        }
        // The last page can go away along with what was on it.
        .onChange(of: pageCount) { page = min(page, pageCount - 1) }
        .onChange(of: firstIndex) { if followsFirstIndex { page = firstIndex / pageSize } }
        // Also when there are new items before it.
        .onChange(of: items.firstIndex { $0.id == revealedID }) { _, index in
            if let index { page = index / pageSize }
        }
    }

    /// As high as with thumbnails, so that nothing below moves when there are some.
    private var emptyRow: some View {
        grid {
            ForEach(0..<Self.columnCount, id: \.self) { _ in
                Button("Empty") {}
                    .buttonStyle(GalleryItemStyle(shape: .rect(cornerRadius: 8), isSelected: false) {
                        Color.clear.aspectRatio(4 / 3, contentMode: .fit)
                    })
                    .hidden()
            }
        }
        .overlay {
            Text(emptyMessage)
                .font(.callout)
                .foregroundStyle(.note)
                .multilineTextAlignment(.center)
        }
    }

    /// Next to each other, to slide with two fingers.
    private var pages: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 2 * Self.margin) {
                ForEach(0..<pageCount, id: \.self) { index in
                    thumbnails(of: items.dropFirst(index * pageSize).prefix(pageSize))
                        .containerRelativeFrame(.horizontal)
                        // VoiceOver would go on to pictures that can't be seen.
                        .accessibilityHidden(index != page)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .scrollPosition(id: Binding { page } set: { if let newPage = $0 { page = newPage } })
        .scrollIndicators(.never)
        // Pages slide in from the edges of the sidebar, and the ring around a picture isn't cut off.
        .contentMargins(Self.margin, for: .scrollContent)
        .padding(-Self.margin)
    }

    private func thumbnails(of items: ArraySlice<Item>) -> some View {
        grid {
            ForEach(items) { thumbnail($0) }
            // As high as a full page, so that nothing below moves. That takes full rows too, as columns
            // can differ by a fraction of a point.
            if let item = items.first {
                ForEach(items.count..<max(items.count, pageSize), id: \.self) { _ in
                    thumbnail(item).hidden().environment(\.isPlaceholder, true)
                }
            }
        }
    }

    /// The columns get narrower or wider along with the sidebar.
    private func grid(@ViewBuilder content: () -> some View) -> some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: Self.columnCount
            ),
            spacing: 10, content: content
        )
    }

    private var pageButtons: some View {
        HStack(spacing: 4) {
            pageButton("Previous Page", systemImage: "chevron.backward", help: "Go back", to: page - 1)
            Text("\(page + 1) of \(pageCount)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.note)
                .accessibilityLabel("Page \(page + 1) of \(pageCount)")
            pageButton("Next Page", systemImage: "chevron.forward", help: "Show more", to: page + 1)
        }
        .frame(maxWidth: .infinity)
    }

    private func pageButton(
        _ title: String, systemImage: String, help: String, to newPage: Int
    ) -> some View {
        IconButton(title: title, systemImage: systemImage, help: help) {
            withAnimation(reduceMotion ? nil : .snappy) { page = newPage }
            AccessibilityNotification.Announcement("Page \(newPage + 1) of \(pageCount)").post()
        }
        .disabled(!(0..<pageCount).contains(newPage))
    }
}

extension EnvironmentValues {
    /// Whether this is only a hidden copy of a thumbnail, to take up space.
    @Entry var isPlaceholder = false
}

/// A picture in a shape, above its name.
struct GalleryItemStyle<Outline: InsettableShape, Picture: View>: ButtonStyle {
    let shape: Outline
    let isSelected: Bool
    @ViewBuilder let picture: Picture
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 6) {
            picture
                .accessibilityHidden(true)
                .modifier(Tile(
                    shape: shape, isSelected: isSelected, isHovered: isHovered,
                    isPressed: configuration.isPressed
                ))
            configuration.label
                .font(.subheadline)
                .fontWeight(isSelected ? .semibold : .regular)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .onHover { isHovered = $0 }
    }
}

/// A place in the current colors.
private struct PlacePicture: View {
    let place: FractalPlace
    let palette: FractalPalette

    var body: some View {
        GeometryReader { geometry in
            let viewport = place.viewport(in: geometry.size)
            FractalPicture(
                set: place.set, viewport: viewport, steps: FractalExplorer.steps(for: viewport),
                palette: palette
            )
        }
        .aspectRatio(4 / 3, contentMode: .fit)
    }
}

/// Cuts out something colorful to pick, and shows its state.
struct Tile<Outline: InsettableShape>: ViewModifier {
    let shape: Outline
    let isSelected: Bool
    let isHovered: Bool
    let isPressed: Bool

    func body(content: Content) -> some View {
        content
            .overlay(.white.opacity(isHovered ? 0.15 : 0))
            .overlay(.black.opacity(isPressed ? 0.3 : 0))
            .clipShape(shape)
            // It can be as dark or light as the sidebar.
            .overlay { shape.strokeBorder(.primary.opacity(0.2)) }
            // With a gap, to be seen next to any colors.
            .overlay {
                if isSelected { shape.inset(by: -4).strokeBorder(.tint, lineWidth: 2) }
            }
    }
}
