import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct FractalSidebarTests {
    static let size = NSSize(width: 300, height: 900)
    /// That of the large picture, next to the sidebar.
    static let pictureSize = CGSize(width: 800, height: 600)

    @Observable final class Model {
        var explorer = FractalExplorer()
        /// Not that of the app, which has the user's palettes.
        let paletteLibrary = PaletteLibrary(defaults: TemporaryDefaults())
        let fractalLibrary = FractalLibrary(defaults: TemporaryDefaults())
        var revealCount = 0

        init(
            page: FractalExplorer.SidebarPage = .formula, formulaTab: FractalExplorer.PickerTab = .sets,
            juliaTab: FractalExplorer.PickerTab = .sets
        ) {
            explorer.sidebarPage = page
            explorer.formulaTab = formulaTab
            explorer.juliaTab = juliaTab
        }

        /// Those of the menu bar.
        var actions: FractalLibraryActions {
            FractalLibraryActions(
                library: fractalLibrary, explorer: Binding { self.explorer } set: { self.explorer = $0 },
                largePictureSize: FractalSidebarTests.pictureSize, undoManager: { nil }, onReveal: {}
            )
        }

        /// As the button does, with its fields.
        func addFormula() { actions.addFormula() }
    }

    struct Host: View {
        @Bindable var model: Model

        var body: some View {
            FractalSidebar(
                explorer: $model.explorer, largePictureSize: FractalSidebarTests.pictureSize,
                paletteLibrary: model.paletteLibrary, fractalLibrary: model.fractalLibrary,
                onReveal: { model.revealCount += 1 }
            ) {}
        }
    }

    private func open(_ model: Model) async throws -> NSWindow {
        let window = NSWindow(size: Self.size)
        window.show(Host(model: model))
        try await updateWindows(for: .milliseconds(400))
        return window
    }

    func type(_ text: String, into field: NSTextField, in window: NSWindow) async throws {
        window.makeFirstResponder(field)
        try await updateWindows(for: .milliseconds(100))
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.selectAll(nil)
        editor.insertText(text, replacementRange: editor.selectedRange())
        try await updateWindows(for: .milliseconds(200))
    }

    @Test func onlyTheCustomFormulaHasFields() async throws {
        let model = Model()
        let window = try await open(model)
        defer { window.close() }
        #expect(window.textFields.isEmpty)
        model.explorer.choose(.tricorn)
        try await updateWindows(for: .milliseconds(200))
        #expect(window.textFields.isEmpty)
        model.addFormula()
        try await updateWindows(for: .milliseconds(200))
        #expect(window.textFields.map(\.stringValue) == ["My Formula", "conj(z)^2 + c", "0"])
    }

    /// Without Return.
    @Test func typingChangesThePicture() async throws {
        let model = Model()
        model.addFormula()
        let window = try await open(model)
        defer { window.close() }
        let fields = Array(window.textFields.dropFirst())
        try #require(fields.count == 2)

        try await type("z^3 + c", into: fields[0], in: window)
        #expect(model.explorer.formula.text == "z^3 + c")
        let set = model.explorer.largeSet
        try await type("z^", into: fields[0], in: window)
        #expect(model.explorer.largeSet == set)
        // It isn't corrected or taken back.
        #expect(fields[0].currentEditor()?.string == "z^")

        try await type("1/2", into: fields[1], in: window)
        #expect(model.explorer.formula.rule.start == Complex(re: 0.5, im: 0))
        #expect(model.explorer.formula.text == "z^3 + c")
    }

    /// What VoiceOver reads for each text field, by label.
    private func hints(in window: NSWindow) -> [String: String?] {
        let fields = window.spokenElements.filter { $0.role == "AXTextField" }
        return Dictionary(fields.map { ($0.label, $0["accessibilityHelp"] as? String) }) { $1 }
    }

    /// Also when coming back to the field.
    @Test(.voiceOver) func voiceOverExplainsWhatIsWrong() async throws {
        let model = Model()
        model.addFormula()
        let window = try await open(model)
        defer { window.close() }
        let field = window.textFields[1]
        try await type("z^", into: field, in: window)
        #expect(hints(in: window)["Next z"] == "This function is incomplete")
        try await type("z^2 + c", into: field, in: window)
        #expect(hints(in: window).keys.contains("Next z"))
        #expect(hints(in: window)["Next z"] != "This function is incomplete")
    }

    // MARK: Tabs

    /// Of Liquid Glass, where the system has them.
    @Test(arguments: [FractalExplorer.SidebarPage.formula, .juliaSet]) func tabsAreGlass(
        page: FractalExplorer.SidebarPage
    ) async throws {
        guard #available(macOS 27, *) else { return }
        let window = try await open(Model(page: page))
        defer { window.close() }
        // The pages, and the sets or places.
        #expect(window.segmentedControls.map(\.role) == [.tabs, .tabs])
    }

    // MARK: Gallery

    /// Those that VoiceOver finds, also if they are on or off. The tabs are radio buttons.
    func buttons(in window: NSWindow) -> [SpokenElement] {
        window.spokenElements.filter { ["AXButton", "AXCheckBox", "AXRadioButton"].contains($0.role) }
    }

    func button(_ label: String, in window: NSWindow) throws -> SpokenElement {
        try #require(buttons(in: window).first { $0.label == label }, "\(label)")
    }

    func isShown(_ label: String, in window: NSWindow) -> Bool {
        buttons(in: window).contains { $0.label == label }
    }

    func shownFormulas(in window: NSWindow) -> [String] {
        let names = Set(FractalFormula.famous.map(\.name))
        return buttons(in: window).map(\.label).filter(names.contains)
    }

    /// Of the formula.
    private func shownPlaces(of model: Model, in window: NSWindow) -> [String] {
        let names = Set(model.explorer.formula.places.map(\.name))
        return buttons(in: window).map(\.label).filter(names.contains)
    }

    /// One is also the name of a place in the Mandelbrot set.
    private func shownJuliaSets(of model: Model, in window: NSWindow) -> [String] {
        let formula = model.explorer.formula
        let names = Set(formula.juliaPlaces.map(\.name)).subtracting(formula.places.map(\.name))
        return buttons(in: window).map(\.label).filter(names.contains)
    }

    /// The names of the thumbnails that are marked.
    func marked(in window: NSWindow) -> [String] {
        buttons(in: window).filter { $0["isAccessibilitySelected"] as? Bool == true }.map(\.label)
    }

    func isEnabled(_ label: String, in window: NSWindow) throws -> Bool {
        try #require(button(label, in: window)["isAccessibilityEnabled"] as? Bool)
    }

    /// - Parameter index: Which one, if there are several, from top to bottom.
    func press(_ label: String, at index: Int = 0, in window: NSWindow) async throws {
        let matches = buttons(in: window).filter { $0.label == label }
        try #require(matches.indices.contains(index), "\(label)")
        matches[index].press()
        try await updateWindows(for: .milliseconds(300))
    }

    /// Six at a time.
    @Test(.voiceOver) func galleryHasPages() async throws {
        let model = Model(formulaTab: .places)
        let window = try await open(model)
        defer { window.close() }
        let names = model.explorer.formula.places.map(\.name)
        #expect(shownPlaces(of: model, in: window) == Array(names[..<6]))
        #expect(try !isEnabled("Previous Page", in: window) && isEnabled("Next Page", in: window))
        // The first ones are those of the upper picker.
        try await press("Next Page", in: window)
        #expect(shownPlaces(of: model, in: window) == Array(names[6...]))
        #expect(try isEnabled("Previous Page", in: window) && !isEnabled("Next Page", in: window))
        try await press("Previous Page", in: window)
        #expect(shownPlaces(of: model, in: window) == Array(names[..<6]))
    }

    /// What the buttons for places that were found are called, or that for all of the set.
    private func foundPlaces(in window: NSWindow) -> [String] {
        buttons(in: window).map(\.label).filter { $0 == "Whole Set" || $0.hasPrefix("Detail at ") }
    }

    /// The formula and the Julia set, whichever is large. Picking one makes it the large one.
    @Test(.voiceOver) func eachPickerHasItsPage() async throws {
        let model = Model()
        let window = try await open(model)
        defer { window.close() }
        let formulas = FractalFormula.famous.map(\.name)
        #expect(shownFormulas(in: window) == formulas)
        #expect(shownJuliaSets(of: model, in: window).isEmpty)
        #expect(marked(in: window) == ["Mandelbrot"])
        try await press("Julia Set", in: window)
        #expect(shownFormulas(in: window).isEmpty)
        #expect(shownJuliaSets(of: model, in: window) == ["Fatou 1906", "Rabbit", "Dendrite"])
        #expect(marked(in: window) == ["Fatou 1906"])

        try await press("Rabbit", in: window)
        #expect(model.explorer.largeSet == FractalPlace.julia[1].set)
        #expect(marked(in: window) == ["Rabbit"])
        try await press("Formula", in: window)
        #expect(shownFormulas(in: window) == formulas && marked(in: window) == ["Mandelbrot"])
        try await press("Mandelbrot", in: window)
        #expect(model.explorer.largeSet == .mandelbrot)
        try await press("Julia Set", in: window)
        #expect(marked(in: window) == ["Rabbit"])

        try await press("Formula", in: window)
        try await press("Cubic", in: window)
        #expect(model.explorer.formula.id == .cubic && !model.explorer.isJuliaLarge)
        #expect(marked(in: window) == ["Cubic"])
        try await press("Julia Set", in: window)
        #expect(shownJuliaSets(of: model, in: window)
            == model.explorer.formula.juliaPlaces[..<3].map(\.name))
        #expect(marked(in: window) == ["Triple Rabbit"])
    }

    /// From the bottom of the window to the button in the last row of a gallery.
    func galleryBottom(_ button: String, in window: NSWindow) throws -> Double {
        try frame(button, in: window).minY - window.frame.minY
    }

    /// They don't change the picture, and nothing below moves, whatever the formula.
    @Test(.voiceOver, arguments: [240, 300, 480])
    func tabsOnlyChangeTheThumbnails(width: Double) async throws {
        let model = Model()
        let window = try await open(model)
        defer { window.close() }
        window.setContentSize(NSSize(width: width, height: 1200))
        try await updateWindows(for: .milliseconds(300))
        let bottom = try galleryBottom("New Formula", in: window)
        try await press("Places", in: window)
        #expect(shownPlaces(of: model, in: window)
            == model.explorer.formula.places[..<6].map(\.name))
        #expect(shownFormulas(in: window).isEmpty)
        #expect(try galleryBottom("Save Place", in: window) == bottom)

        try await press("Julia Set", in: window)
        #expect(shownJuliaSets(of: model, in: window).count == 3)
        let field = try #require(window.textFields.first)
        func position() -> Double { field.convert(NSPoint.zero, to: nil).y }
        let before = position()
        try await press("Places", in: window)
        #expect(shownJuliaSets(of: model, in: window).isEmpty)
        #expect(model.explorer.largeSet == .mandelbrot && model.explorer.jumpCount == 0)
        #expect(position() == before)
        for formula in FractalFormula.famous {
            model.explorer.choose(formula.id)
            try await updateWindows(for: .milliseconds(200))
            #expect(position() == before, "\(formula.name)")
        }

        try await press("Formula", in: window)
        try await press("Formulas", in: window)
        #expect(shownFormulas(in: window).count == 6)
        for formula in FractalFormula.famous {
            model.explorer.choose(formula.id)
            try await updateWindows(for: .milliseconds(200))
            #expect(try galleryBottom("New Formula", in: window) == bottom, "\(formula.name)")
        }
    }

    /// Three at a time.
    @Test(.voiceOver) func juliaSetsAndTheirPlacesHaveGalleries() async throws {
        let model = Model(page: .juliaSet), size = Self.pictureSize
        let sets = model.explorer.formula.juliaPlaces, names = sets.map(\.name)
        let window = try await open(model)
        defer { window.close() }
        #expect(shownJuliaSets(of: model, in: window) == Array(names[..<3]))
        try await press("Next Page", in: window)
        #expect(shownJuliaSets(of: model, in: window) == Array(names[3..<6]))
        try await press(names[4], in: window)
        #expect(model.explorer.isShowing(sets[4], in: size))

        try await press("Places", in: window)
        try await waitUntil { foundPlaces(in: window).count == 3 }
        #expect(foundPlaces(in: window) == ["Whole Set", "Detail at 5× zoom", "Detail at 20× zoom"])
        // Goes there within the same set.
        try await press("Detail at 20× zoom", in: window)
        #expect(model.explorer.isUsingJuliaSet(of: sets[4]) && !model.explorer.isShowing(sets[4], in: size))
        #expect(abs(size.width / model.explorer.viewport(in: size).scale - 0.2) < 1e-9)
        try await press("Next Page", in: window)
        #expect(foundPlaces(in: window).count == 3 && !foundPlaces(in: window).contains("Whole Set"))
        try await press("Previous Page", in: window)
        try await press("Whole Set", in: window)
        #expect(model.explorer.isShowing(sets[4], in: size))

        // Opens at the page with the one in use.
        try await press("Julia Sets", in: window)
        #expect(shownJuliaSets(of: model, in: window) == Array(names[3..<6]))
    }

    /// Those of another set would change c back. Also while the Julia set is the small one.
    @Test(.voiceOver, arguments: [true, false]) func placesFollowThePoint(isJuliaLarge: Bool) async throws {
        let model = Model(page: .juliaSet, juliaTab: .places)
        model.explorer.visit(FractalPlace.julia[1], in: Self.size)
        if !isJuliaLarge { model.explorer.swap() }
        let window = try await open(model)
        defer { window.close() }
        try await waitUntil { foundPlaces(in: window).count == 3 }
        #expect(model.explorer.isJuliaLarge == isJuliaLarge)
        let field = try #require(window.textFields.first)
        let before = field.convert(NSPoint.zero, to: nil).y

        // One without a name, and then one with fewer places.
        for (c, count) in [(Complex(re: -0.62, im: 0.43), 3), (Complex(re: 0.1875, im: 0), 2)] {
            model.explorer.c = c
            try await updateWindows(for: .milliseconds(100))
            try await waitUntil { foundPlaces(in: window).count == count }
            #expect(foundPlaces(in: window).count == count)
            // Asking whether it is enabled fails until it has been found.
            try await waitUntil {
                isShown("Detail at 5× zoom", in: window)
                    && (try? isEnabled("Detail at 5× zoom", in: window)) == true
            }
            try await press("Detail at 5× zoom", in: window)
            #expect(model.explorer.c == c && model.explorer.isJuliaLarge)
            if !isJuliaLarge { model.explorer.swap() }
            // Nothing below moves.
            #expect(field.convert(NSPoint.zero, to: nil).y == before)
        }
    }

    /// Its fields are there instead, and a button to go back.
    @Test(.voiceOver) func newFormulaTakesThePlaceOfThePicker() async throws {
        let model = Model()
        model.explorer.choose(.tricorn)
        let window = try await open(model)
        defer { window.close() }
        #expect(isShown("Places", in: window) && !isShown("Delete Formula", in: window))

        // Always at the same place, like those of the other galleries.
        #expect(try isEnabled("New Formula", in: window))
        #expect(!isShown("Edit Formula", in: window))
        try await press("New Formula", in: window)
        #expect(model.explorer.formula.name == "My Formula")
        let name = try #require(window.textFields.first)
        #expect(name.stringValue == "My Formula" && window.textFields.count == 3)
        try await type("Bat", into: name, in: window)
        let labels = Set(buttons(in: window).map(\.label))
        #expect(labels.isSuperset(of: ["Formulas", "Delete Formula"]))
        #expect(labels.isDisjoint(with: ["Places", "Tricorn", "New Formula", "Next Page"]))

        try await press("Formulas", in: window)
        #expect(model.explorer.formula.name == "Bat" && window.textFields.isEmpty)
        #expect(marked(in: window).first == "Bat" && shownFormulas(in: window).isEmpty)
        #expect(isShown("Edit Formula", in: window))
        #expect(isShown("Places", in: window) && !isShown("Delete Formula", in: window))
    }

    /// Otherwise it would seem that no place is picked.
    @Test(.voiceOver) func galleryOpensAtThePlaceThatIsShown() async throws {
        let model = Model(formulaTab: .places)
        let window = try await open(model)
        defer { window.close() }
        let names = model.explorer.formula.places.map(\.name)
        try await press("Next Page", in: window)
        try await press(names[7], in: window)
        #expect(model.explorer.isShowing(model.explorer.formula.places[7], in: Self.pictureSize))
        // Picking doesn't turn the page.
        #expect(shownPlaces(of: model, in: window) == Array(names[6...]))

        model.explorer.choose(.cubic)
        try await updateWindows(for: .milliseconds(300))
        #expect(shownPlaces(of: model, in: window)
            == model.explorer.formula.places[..<6].map(\.name))
        model.explorer.choose(.mandelbrot)
        try await updateWindows(for: .milliseconds(300))
        #expect(shownPlaces(of: model, in: window) == Array(names[6...]))
    }

    /// Three next to each other, however wide the sidebar is.
    @Test(.voiceOver, arguments: [240, 300, 480]) func galleryHasThreeColumns(width: Double) async throws {
        let model = Model(formulaTab: .places)
        let window = try await open(model)
        defer { window.close() }
        window.setContentSize(NSSize(width: width, height: 1000))
        try await updateWindows(for: .milliseconds(300))
        let names = Set(model.explorer.formula.places.map(\.name))
        let frames = buttons(in: window).filter { names.contains($0.label) }.compactMap(\.frame)
        #expect(frames.count == 6)
        #expect(Set(frames.map { $0.midX.rounded() }).count == 3)
        #expect(Set(frames.map { $0.midY.rounded() }).count == 2)
    }

    /// Slides two fingers on a trackpad, with the pointer over the first picture. Negative moves the
    /// content to the left or up.
    private func slide(x: Double = 0, y: Double = 0, in window: NSWindow) async throws {
        let content = try #require(window.contentView)
        let names = Set(FractalFormula.famous.flatMap { $0.places + $0.juliaPlaces }.map(\.name))
        let frame = try #require(buttons(in: window).first { names.contains($0.label) }?.frame)
        let point = window.convertPoint(fromScreen: CGPoint(x: frame.midX, y: frame.midY))
        let view = try #require(content.hitTest(content.superview?.convert(point, from: nil) ?? point))
        let count = 10
        // Began, changed and ended, as in CGScrollPhase. The first one moves too, as on a trackpad: it
        // decides which scroll view gets the others.
        for phase in [1] + Array(repeating: 2, count: count - 1) + [4] {
            let moves = phase != 4
            let event = try #require(CGEvent(
                scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                wheel1: moves ? Int32(y / Double(count)) : 0,
                wheel2: moves ? Int32(x / Double(count)) : 0, wheel3: 0
            ))
            event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            event.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase))
            event.timestamp = CGEventTimestamp(DispatchTime.now().uptimeNanoseconds)
            view.scrollWheel(with: try #require(NSEvent(cgEvent: event)))
            try await Task.sleep(for: .milliseconds(16))
        }
        try await updateWindows(for: .milliseconds(900))
    }

    /// The pages follow the fingers, and the buttons follow the pages.
    @Test(.voiceOver) func slidingTurnsThePage() async throws {
        let model = Model(formulaTab: .places)
        let window = try await open(model)
        defer { window.close() }
        let names = model.explorer.formula.places.map(\.name)
        try await slide(x: -200, in: window)
        #expect(shownPlaces(of: model, in: window) == Array(names[6...]))
        #expect(try isEnabled("Previous Page", in: window) && !isEnabled("Next Page", in: window))
        // There is nothing after the last page.
        try await slide(x: -200, in: window)
        #expect(shownPlaces(of: model, in: window) == Array(names[6...]))
        try await slide(x: 200, in: window)
        #expect(shownPlaces(of: model, in: window) == Array(names[..<6]))
        // Too little to turn the page.
        try await slide(x: -30, in: window)
        #expect(shownPlaces(of: model, in: window) == Array(names[..<6]))
        #expect(model.explorer.isShowing(model.explorer.formula.places[0], in: Self.pictureSize))
    }

    /// Also with the pointer over the pictures.
    @Test(.voiceOver) func slidingUpAndDownMovesTheSidebar() async throws {
        let model = Model(formulaTab: .places)
        let window = try await open(model)
        defer { window.close() }
        // Too low for a page.
        window.setContentSize(NSSize(width: 300, height: 300))
        try await updateWindows(for: .milliseconds(300))
        let before = try galleryBottom("Save Place", in: window)
        try await slide(y: -80, in: window)
        #expect(try galleryBottom("Save Place", in: window) > before + 40)
        #expect(shownPlaces(of: model, in: window)
            == model.explorer.formula.places[..<6].map(\.name))

        // The others start at their top, and so does this one again.
        let clip = try #require(pageScrollView(in: window)?.contentView)
        #expect(clip.bounds.minY > 40)
        for page in ["Style", "Julia Set", "Formula"] {
            try await press(page, in: window)
            #expect(try #require(pageScrollView(in: window)?.contentView).bounds.minY <= 0, "\(page)")
        }
    }

    /// A page stays in place when the sidebar gets wider.
    @Test(.voiceOver) func pageStaysWhenResizing() async throws {
        let model = Model(formulaTab: .places)
        let window = try await open(model)
        defer { window.close() }
        let names = model.explorer.formula.places[6...].map(\.name)
        try await press("Next Page", in: window)
        for width in [480.0, 240, 300] {
            window.setContentSize(NSSize(width: width, height: 900))
            try await updateWindows(for: .milliseconds(400))
            #expect(shownPlaces(of: model, in: window) == names)
            let frames = buttons(in: window).filter { names.contains($0.label) }.compactMap(\.frame)
            let left = try #require(frames.map(\.minX).min()) - window.frame.minX
            let right = try #require(frames.map(\.maxX).max()) - window.frame.minX
            #expect(abs(left - 12) < 2 && abs(right - (width - 12)) < 2, "\(width): \(left) to \(right)")
        }
    }

    // MARK: Pages

    /// That of the whole page. Those of the galleries are in it.
    private func pageScrollView(in window: NSWindow) -> NSScrollView? {
        window.contentView?.views(of: NSScrollView.self).max { $0.frame.height < $1.frame.height }
    }

    /// Without scrolling, in windows that are lower than usual.
    /// Thumbnails are larger in a wider sidebar.
    @Test(arguments: [(240, 444), (300, 444), (480, 480)])
    func pagesFit(width: Double, height: Double) async throws {
        let model = Model()
        let window = try await open(model)
        defer { window.close() }
        // A whole window has 52 more points at the top, and 32 more for the button at the bottom.
        window.setContentSize(NSSize(width: width, height: height))
        func check(_ name: String) async throws {
            try await updateWindows(for: .milliseconds(300))
            let scrollView = try #require(pageScrollView(in: window))
            let height = try #require(scrollView.documentView).frame.height
            #expect(height > 200 && height <= scrollView.contentView.bounds.height, "\(name)")
        }
        for page in FractalExplorer.SidebarPage.allCases {
            model.explorer.sidebarPage = page
            try await check("\(page)")
        }
        model.addFormula()
        try await check("Formula editor")
        let palette = addPalette("One", to: model)
        model.explorer.sidebarPage = .style
        model.explorer.palette = palette
        model.explorer.editedPaletteID = palette.id
        try await check("Palette editor")
    }

    @Test(.voiceOver) func pagesDontChangeThePicture() async throws {
        let model = Model()
        let window = try await open(model)
        defer { window.close() }
        for page in ["Julia Set", "Style", "Formula"] {
            try await press(page, in: window)
            #expect(window.textFields.count == (page == "Julia Set" ? 2 : 0))
            #expect(shownPalettes(of: model, in: window).isEmpty == (page != "Style"))
        }
        #expect(model.explorer.largeSet == .mandelbrot && model.explorer.jumpCount == 0)
    }

    /// Without Return, as when leaving a field.
    @Test(.voiceOver) func typingIsKeptWhenLeavingThePage() async throws {
        let model = Model(page: .juliaSet)
        let window = try await open(model)
        defer { window.close() }
        try await type("0.25", into: window.textFields[0], in: window)
        #expect(model.explorer.c.re != 0.25)
        try await press("Formula", in: window)
        #expect(model.explorer.c.re == 0.25)

        // The fields are still there, also with what can't be read yet.
        try await press("New Formula", in: window)
        try await type("z^4 + c", into: window.textFields[1], in: window)
        try await press("Julia Set", in: window)
        #expect(isShown("Julia Sets", in: window) && window.textFields[0].stringValue == "0.25")
        #expect(!isShown("Natural Input", in: window))
        try await press("Formula", in: window)
        #expect(window.textFields.map(\.stringValue) == ["My Formula", "z^4 + c", "0"])
        #expect(isShown("Natural Input", in: window))
    }

    // MARK: Colors

    /// The names of the palettes that VoiceOver finds.
    private func shownPalettes(of model: Model, in window: NSWindow) -> [String] {
        let names = Set(model.paletteLibrary.all.map(\.name))
        return buttons(in: window).map(\.label).filter(names.contains)
    }

    func frame(_ label: String, in window: NSWindow) throws -> CGRect {
        try #require(button(label, in: window).frame)
    }

    /// With the description of the interface that VoiceOver uses.
    func withSidebar(_ model: Model, _ body: (NSWindow) async throws -> Void) async throws {
        try await withVoiceOver {
            let window = try await open(model)
            defer { window.close() }
            window.setContentSize(NSSize(width: 300, height: 1300))
            try await updateWindows(for: .milliseconds(300))
            try await body(window)
        }
    }

    private func addPalette(_ name: String, to model: Model) -> FractalPalette {
        let palette = model.paletteLibrary.copy(of: FractalPalette.all[0], named: name)
        _ = model.paletteLibrary.apply(.insert(palette, at: model.paletteLibrary.custom.count))
        return palette
    }

    /// Those of the colors, as the galleries above can have some too.
    private func turnPage(_ title: String, in window: NSWindow) async throws {
        let count = buttons(in: window).filter { $0.label == title }.count
        try await press(title, at: count - 1, in: window)
    }

    /// The names are of colors only, so that other galleries don't count.
    @Test func colorsHavePagesOfNine() async throws {
        let model = Model(page: .style)
        try await withSidebar(model) { window in
            let names = FractalPalette.all.map(\.name)
            #expect(shownPalettes(of: model, in: window) == Array(names[..<9]))
            for width in [240.0, 300, 480] {
                window.setContentSize(NSSize(width: width, height: 1300))
                try await updateWindows(for: .milliseconds(300))
                let frames = try names[..<9].map { try frame($0, in: window) }
                #expect(Set(frames.map { $0.midX.rounded() }).count == 3)
                #expect(Set(frames.map { $0.midY.rounded() }).count == 3)
            }
            let position = try frame("New Palette", in: window)
            for page in 1...3 {
                try await turnPage("Next Page", in: window)
                #expect(shownPalettes(of: model, in: window)
                    == Array(names[(page * 9)..<min(names.count, page * 9 + 9)]))
                // Also below the last page, which isn't full.
                #expect(try frame("New Palette", in: window) == position)
            }
            try await press(names[27], in: window)
            #expect(model.explorer.palette == FractalPalette.all[27])
            #expect(marked(in: window).contains(names[27]))
        }
    }

    @Test func colorsOpenAtThoseInUse() async throws {
        let model = Model(page: .style)
        model.explorer.palette = FractalPalette.all[12]
        try await withSidebar(model) { window in
            #expect(shownPalettes(of: model, in: window) == FractalPalette.all[9..<18].map(\.name))
        }
    }

    @Test func newPaletteStartsFromTheOneInUse() async throws {
        let model = Model(page: .style)
        model.explorer.palette = FractalPalette.all[4]
        try await withSidebar(model) { window in
            #expect(!isShown("Edit Palette", in: window))
            try await press("New Palette", in: window)
            let palette = try #require(model.paletteLibrary.custom.first)
            #expect(palette.name == "My Palette" && palette.stops == FractalPalette.all[4].stops)
            #expect(model.explorer.palette == palette)
            #expect(window.textFields.last?.stringValue == "My Palette")
            #expect(shownPalettes(of: model, in: window).isEmpty)

            try await press("Colors", in: window)
            #expect(shownPalettes(of: model, in: window)
                == FractalPalette.all[27...].map(\.name) + ["My Palette"])
            try await press("Edit Palette", in: window)
            #expect(window.textFields.last?.stringValue == "My Palette")

            // Undone from the editor, which has nothing to edit anymore.
            window.undoManager?.undo()
            try await updateWindows(for: .milliseconds(300))
            #expect(model.paletteLibrary.custom.isEmpty && model.explorer.palette == FractalPalette.all[4])
            #expect(shownPalettes(of: model, in: window).contains(FractalPalette.all[4].name))
            #expect(model.revealCount == 1)
            window.undoManager?.redo()
            #expect(model.paletteLibrary.custom == [palette] && model.explorer.palette == palette)
        }
    }

    @Test func colorsCanBeAddedAndRemoved() async throws {
        let model = Model(page: .style)
        try await withSidebar(model) { window in
            try await press("New Palette", in: window)
            func count() -> Int { model.explorer.palette.stops.count }
            let stops = model.explorer.palette.stops
            #expect(count() == 5)
            for _ in 0..<3 { try await press("Add Color", in: window) }
            #expect(count() == 8)
            #expect(buttons(in: window).filter { $0.label.hasPrefix("Color ") }.count == 8)
            #expect(try !isEnabled("Add Color", in: window))
            for _ in 0..<6 { try await press("Remove Last Color", in: window) }
            #expect(model.explorer.palette.stops == Array(stops[..<2]))
            #expect(try !isEnabled("Remove Last Color", in: window))
            for _ in 0..<9 { window.undoManager?.undo() }
            #expect(model.explorer.palette.stops == stops)
            #expect(model.paletteLibrary.custom.map(\.stops) == [stops])
        }
    }

    @Test func colorPanelChangesThePicture() async throws {
        let model = Model(page: .style)
        let panel = NSColorPanel.shared
        defer { panel.close() }
        try await withSidebar(model) { window in
            try await press("New Palette", in: window)
            let stops = model.explorer.palette.stops
            try await press("Color 2", in: window)
            #expect(panel.isVisible && marked(in: window).contains("Color 2"))
            panel.choose(NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
            panel.choose(NSColor(srgbRed: 0, green: 1, blue: 0, alpha: 1))
            #expect(model.explorer.palette.stops == [stops[0], 0x00FF00] + stops[2...])
            #expect(model.paletteLibrary.custom == [model.explorer.palette])

            // Both at once. Choosing again is a new change.
            window.undoManager?.undo()
            #expect(model.explorer.palette.stops == stops)
            panel.choose(NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
            #expect(model.explorer.palette.stops[1] == 0x0000FF)
            window.undoManager?.undo()
            #expect(model.explorer.palette.stops == stops)

            // The panel has nothing to change afterwards.
            try await press("Color 5", in: window)
            try await press("Remove Last Color", in: window)
            #expect(!panel.isVisible)
            panel.choose(.magenta)
            #expect(model.explorer.palette.stops == Array(stops[..<4]))
            try await press("Color 1", in: window)
            try await press("Colors", in: window)
            #expect(!panel.isVisible)
            panel.choose(.magenta)
            #expect(model.explorer.palette.stops == Array(stops[..<4]))
        }
    }

    @Test func paletteCanBeRenamed() async throws {
        let model = Model(page: .style)
        try await withSidebar(model) { window in
            try await press("New Palette", in: window)
            let field = try #require(window.textFields.last)
            try await type("Ocean", into: field, in: window)
            // Without Return.
            #expect(model.paletteLibrary.custom.map(\.name) == ["Ocean"])
            #expect(model.explorer.palette.name == "Ocean")
            window.makeFirstResponder(nil)
            try await updateWindows(for: .milliseconds(200))
            window.undoManager?.undo()
            try await updateWindows(for: .milliseconds(200))
            #expect(model.paletteLibrary.custom.map(\.name) == ["My Palette"])
            #expect(field.stringValue == "My Palette")
            window.undoManager?.redo()
            try await updateWindows(for: .milliseconds(200))
            #expect(field.stringValue == "Ocean")

            // Nothing is left of it.
            try await type("", into: field, in: window)
            window.makeFirstResponder(nil)
            try await updateWindows(for: .milliseconds(200))
            #expect(field.stringValue == "Ocean")
            #expect(model.paletteLibrary.custom.map(\.name) == ["Ocean"])
        }
    }

    @Test func deletedPaletteComesBack() async throws {
        let model = Model(page: .style)
        let one = addPalette("One", to: model), other = addPalette("Other", to: model)
        model.explorer.palette = other
        model.explorer.editedPaletteID = other.id
        try await withSidebar(model) { window in
            try await press("Delete Palette", in: window)
            #expect(model.paletteLibrary.custom == [one] && model.explorer.palette == one)
            #expect(marked(in: window).contains("One"))
            window.undoManager?.undo()
            #expect(model.paletteLibrary.custom == [one, other] && model.explorer.palette == other)
        }
    }

    /// The page stays when another one than that in use goes away.
    @Test func paletteCanGoAwayElsewhere() async throws {
        let model = Model(page: .style)
        let palettes = (1...7).map { addPalette("Palette \($0)", to: model) }
        try await withSidebar(model) { window in
            for _ in 0..<4 { try await turnPage("Next Page", in: window) }
            #expect(shownPalettes(of: model, in: window) == ["Palette 7"])
            // The last page goes with it.
            _ = model.paletteLibrary.apply(.remove(palettes[6].id))
            try await updateWindows(for: .milliseconds(500))
            #expect(shownPalettes(of: model, in: window)
                == FractalPalette.all[27...].map(\.name) + palettes[..<6].map(\.name))
            #expect(model.explorer.palette == FractalPalette.all[0])
        }
    }

    // MARK: Grid

    /// Between the zoom buttons and the switch for the mode, in the main window. The graph always has one.
    @Test(.voiceOver) func buttonShowsTheGrid() async throws {
        let window = NSWindow(size: CGSize(width: 1100, height: 700))
        window.show(ContentView(mode: .fractal))
        defer { window.close() }
        try await updateWindows(for: .milliseconds(400))

        let grid = try frame("Grid", in: window), zoom = try frame("Zoom In", in: window)
        let mode = try frame("2D", in: window)
        #expect(zoom.maxX <= grid.minX)
        // On screen, y goes up.
        #expect(mode.minY > grid.maxY && mode.minX < zoom.minX)
        #expect(abs(grid.midY - zoom.midY) < 1)
        #expect(abs(grid.width - grid.height) < 1 && grid.width >= 28)

        for isShown in [true, false] {
            try await press("Grid", in: window)
            #expect(try button("Grid", in: window).isOn == isShown)
        }
        // The graph has its own, which is on at first and at the same place.
        try await press("2D", in: window)
        #expect(try button("Grid", in: window).isOn == true)
        #expect(try frame("Grid", in: window) == grid)
    }

    // MARK: Messages

    /// Nothing below the message moves while typing.
    @Test(.voiceOver) func messagesHaveRoom() async throws {
        let model = Model()
        model.addFormula()
        let window = try await open(model)
        defer { window.close() }
        let before = window.textFields.map { $0.convert(NSPoint.zero, to: nil) }
        let button = try frame("Delete Formula", in: window)
        try await type("z^2 for z < 3", into: window.textFields[1], in: window)
        try await type("z", into: window.textFields[2], in: window)
        #expect(window.textFields.map { $0.convert(NSPoint.zero, to: nil) } == before)
        #expect(try frame("Delete Formula", in: window) == button)
    }
}
