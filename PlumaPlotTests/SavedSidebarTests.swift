import AppKit
import Testing
@testable import PlumaPlot

/// Saving formulas, places and Julia sets in the sidebar.
extension FractalSidebarTests {
    private func zoom(_ model: Model) {
        model.explorer.zoom(by: 5, around: CGPoint(x: 300, y: 200), in: Self.pictureSize, glides: false)
    }

    /// Where a name is typed, next to the sidebar.
    private func popover(of window: NSWindow) -> NSWindow? {
        window.childWindows?.first { !$0.textFields.isEmpty }
    }

    private func close(_ popover: NSWindow, of window: NSWindow) async throws {
        popover.performClose(nil)
        // One without a title bar doesn't have to close that way.
        if self.popover(of: window) != nil { popover.cancelOperation(nil) }
        try await waitUntil { self.popover(of: window) == nil }
        try await updateWindows(for: .milliseconds(300))
    }

    func addFormula(_ name: String, _ text: String = "z^5 + c", to model: Model) -> String {
        let id = UUID().uuidString
        _ = model.fractalLibrary.apply(.insert(formulas: [(model.fractalLibrary.formulas.count, SavedFormula(
            id: id, name: name, text: text, start: "0", point: Complex(re: 0.4, im: 0.3)
        ))], places: []))
        return id
    }

    @Test func placeCanBeSavedAndNamed() async throws {
        let model = Model(formulaTab: .places)
        try await withSidebar(model) { window in
            #expect(try !isEnabled("Save Place", in: window) && !isShown("Edit Name", in: window))
            zoom(model)
            try await updateWindows(for: .milliseconds(200))
            let position = try frame("Save Place", in: window)
            try await press("Save Place", in: window)
            #expect(model.fractalLibrary.places.map(\.name) == ["My Place"])
            // Named right away, also as the button for it is dimmed by now.
            try await waitUntil { popover(of: window) != nil }
            let popover = try #require(popover(of: window))
            let field = try #require(popover.textFields.first)
            #expect(field.stringValue == "My Place" && field.isEnabled)
            try await type("Cove", into: field, in: popover)
            #expect(model.fractalLibrary.places.map(\.name) == ["Cove"])
            #expect(!isShown("Delete Place", in: popover))
            try await close(popover, of: window)

            // On a page of its own, marked, and nothing moved.
            #expect(isShown("Cove", in: window) && marked(in: window).contains("Cove"))
            #expect(try frame("Save Place", in: window) == position)
            #expect(try !isEnabled("Save Place", in: window))
            // Both the place and its name.
            window.undoManager?.undo()
            try await updateWindows(for: .milliseconds(300))
            #expect(model.fractalLibrary.places.isEmpty && !isShown("Cove", in: window))
            window.undoManager?.redo()
            #expect(model.fractalLibrary.places.map(\.name) == ["Cove"])

            model.explorer.goHome(in: Self.pictureSize)
            try await updateWindows(for: .milliseconds(200))
            #expect(!isShown("Edit Name", in: window))
        }
    }

    /// From the menu bar, whichever page is open.
    @Test(arguments: [true, false]) func savingFromTheMenuOpensThePage(isJuliaLarge: Bool) async throws {
        let model = Model(page: .style)
        if isJuliaLarge { model.explorer.swap() }
        zoom(model)
        try await withSidebar(model) { window in
            model.actions.saveShownPlace()
            try await waitUntil { popover(of: window) != nil }
            #expect(model.explorer.sidebarPage == (isJuliaLarge ? .juliaSet : .formula))
            let popover = try #require(popover(of: window))
            try await type("Cove", into: try #require(popover.textFields.first), in: popover)
            try await close(popover, of: window)
            #expect(marked(in: window) == ["Cove"])
        }
    }

    @Test func savedPlaceCanBeRenamedAndDeleted() async throws {
        let model = Model(formulaTab: .places)
        model.explorer.visit(FractalPlace.mandelbrot[3], in: Self.pictureSize)
        zoom(model)
        let part = model.explorer.capturePart(in: Self.pictureSize)
        _ = model.fractalLibrary.apply(.insert(formulas: [], places: [(0, SavedPlace(
            id: "a", name: "Bay", formulaID: .mandelbrot, c: nil, part: part
        ))]))
        try await withSidebar(model) { window in
            #expect(marked(in: window).contains("Bay"))
            try await press("Edit Name", in: window)
            var popover = try #require(popover(of: window))
            try await type("Cove", into: try #require(popover.textFields.first), in: popover)
            try await close(popover, of: window)
            #expect(isShown("Cove", in: window))
            #expect(window.undoManager?.undoActionName == "Rename Place")
            window.undoManager?.undo()
            #expect(model.fractalLibrary.places.map(\.name) == ["Bay"])

            // Nothing is left of it.
            try await updateWindows(for: .milliseconds(200))
            try await press("Edit Name", in: window)
            popover = try #require(self.popover(of: window))
            let field = try #require(popover.textFields.first)
            try await type("B", into: field, in: popover)
            try await type("", into: field, in: popover)
            try await close(popover, of: window)
            #expect(model.fractalLibrary.places.map(\.name) == ["Bay"])

            try await press("Edit Name", in: window)
            popover = try #require(self.popover(of: window))
            let viewport = model.explorer.viewport(in: Self.pictureSize)
            try await press("Delete Place", in: popover)
            #expect(model.fractalLibrary.places.isEmpty)
            #expect(model.explorer.viewport(in: Self.pictureSize) == viewport)
            #expect(window.undoManager?.undoActionName == "Delete Place")
            window.undoManager?.undo()
            #expect(model.fractalLibrary.places.map(\.name) == ["Bay"] && model.revealCount == 2)
        }
    }

    /// With both galleries, and a hint while there are no Julia sets.
    @Test func typedFormulaHasGalleries() async throws {
        let model = Model()
        try await withSidebar(model) { window in
            try await press("New Formula", in: window)
            try await type("z^5 + c", into: window.textFields[1], in: window)
            try await press("Formulas", in: window)
            #expect(model.fractalLibrary.formulas.map(\.text) == ["z^5 + c"])
            #expect(isShown("My Formula", in: window) && marked(in: window).contains("My Formula"))
            try await press("Julia Set", in: window)
            #expect(isShown("Julia Sets", in: window) && window.textFields.count == 2)

            // The first Julia set takes the place of the hint, and nothing below moves.
            let position = try frame("Save Julia Set", in: window)
            #expect(try isEnabled("Save Julia Set", in: window))
            try await press("Save Julia Set", in: window)
            let popover = try #require(popover(of: window))
            try await close(popover, of: window)
            #expect(marked(in: window).contains("My Julia Set"))
            #expect(try frame("Save Julia Set", in: window) == position)
            #expect(try !isEnabled("Save Julia Set", in: window))
        }
    }

    @Test func savedFormulaCanBeEdited() async throws {
        let model = Model()
        let id = addFormula("Five", to: model)
        model.explorer.open(model.fractalLibrary.fractalFormulas[0])
        try await withSidebar(model) { window in
            try await press("Edit Formula", in: window)
            #expect(!isShown("Places", in: window))
            let fields = window.textFields
            #expect(fields.map(\.stringValue).prefix(3) == ["Five", "z^5 + c", "0"])
            try await type("Six", into: fields[0], in: window)
            try await type("z^6 + c", into: fields[1], in: window)
            #expect(model.fractalLibrary.formulas.map(\.name) == ["Six"])
            #expect(model.explorer.formula.text == "z^6 + c" && model.explorer.formula.name == "Six")
            // The last one that could be read stays.
            try await type("z^", into: fields[1], in: window)
            #expect(model.fractalLibrary.formulas.map(\.text) == ["z^6 + c"])
            #expect(fields[1].currentEditor()?.string == "z^")
            try await type("i/2", into: fields[2], in: window)
            #expect(model.explorer.formula.rule.start == Complex(re: 0, im: 0.5))
            window.makeFirstResponder(nil)
            try await updateWindows(for: .milliseconds(200))

            // Each field by itself.
            #expect(window.undoManager?.undoActionName == "Edit Formula")
            window.undoManager?.undo()
            try await updateWindows(for: .milliseconds(200))
            #expect(model.fractalLibrary.formulas.map(\.start) == ["0"] && fields[2].stringValue == "0")
            #expect(fields[1].stringValue == "z^6 + c")
            window.undoManager?.undo()
            #expect(model.fractalLibrary.formulas.map(\.text) == ["z^5 + c"])
            #expect(window.undoManager?.undoActionName == "Rename Formula")
            window.undoManager?.undo()
            try await updateWindows(for: .milliseconds(200))
            #expect(model.fractalLibrary.formulas.map(\.name) == ["Five"] && fields[0].stringValue == "Five")
            window.undoManager?.redo()
            try await updateWindows(for: .milliseconds(200))
            #expect(fields[0].stringValue == "Six")

            // Nothing is left of the name.
            try await type("", into: fields[0], in: window)
            try await press("Formulas", in: window)
            #expect(model.fractalLibrary.formulas.map(\.name) == ["Six"] && isShown("Six", in: window))
            #expect(model.explorer.formula.id == .saved(id))

            // Without leaving the field first.
            try await press("Edit Formula", in: window)
            let field = try #require(window.textFields.dropFirst().first)
            try await type("z^7 + c", into: field, in: window)
            try await press("Formulas", in: window)
            #expect(window.undoManager?.undoActionName == "Edit Formula")
            window.undoManager?.undo()
            #expect(model.fractalLibrary.formulas.map(\.text) == ["z^5 + c"])

            try await press("Edit Formula", in: window)
            try await press("Delete Formula", in: window)
            #expect(model.fractalLibrary.formulas.isEmpty && model.explorer.formula.id == .mandelbrot)
            #expect(isShown("Places", in: window))
            window.undoManager?.undo()
            #expect(model.explorer.formula.id == .saved(id))
        }
    }

    /// A second page of formulas, either tab, and formulas with few or no places.
    @Test(arguments: [240, 300, 480]) func nothingMovesWithSavedOnes(width: Double) async throws {
        let model = Model()
        try await withSidebar(model) { window in
            window.setContentSize(NSSize(width: width, height: 1300))
            try await updateWindows(for: .milliseconds(300))
            let bottom = try galleryBottom("New Formula", in: window)
            for name in ["One", "Two"] { _ = addFormula(name, to: model) }
            try await updateWindows(for: .milliseconds(200))
            #expect(shownFormulas(in: window).count == 6)
            #expect(try galleryBottom("New Formula", in: window) == bottom)
            for formula in model.fractalLibrary.fractalFormulas {
                model.explorer.open(formula)
                for (tab, button) in [
                    (FractalExplorer.PickerTab.places, "Save Place"), (.sets, "New Formula")
                ] {
                    model.explorer.formulaTab = tab
                    try await updateWindows(for: .milliseconds(300))
                    #expect(try galleryBottom(button, in: window) == bottom, "\(formula.name) \(tab)")
                }
                #expect(marked(in: window).first == formula.name)
            }

            model.explorer.choose(.mandelbrot)
            model.explorer.sidebarPage = .juliaSet
            try await updateWindows(for: .milliseconds(300))
            let field = try #require(window.textFields.first)
            @MainActor func position() -> Double { field.convert(NSPoint.zero, to: nil).y }
            let before = position()
            for formula in model.fractalLibrary.fractalFormulas {
                model.explorer.open(formula)
                for tab in [FractalExplorer.PickerTab.places, .sets] {
                    model.explorer.juliaTab = tab
                    try await updateWindows(for: .milliseconds(300))
                    #expect(position() == before, "\(formula.name) \(tab)")
                }
            }
        }
    }

    /// Found places have no names. A saved one takes the place of the same one that was found.
    @Test func foundPlaceCanBeSaved() async throws {
        let model = Model(page: .juliaSet, juliaTab: .places)
        model.explorer.c = Complex(re: -0.62, im: 0.43)
        try await withSidebar(model) { window in
            #expect(try !isEnabled("Save Place", in: window))
            // Asking whether it is enabled fails until it has been found.
            try await waitUntil {
                isShown("Detail at 5× zoom", in: window)
                    && (try? isEnabled("Detail at 5× zoom", in: window)) == true
            }
            try await press("Detail at 5× zoom", in: window)
            #expect(try isEnabled("Save Place", in: window))
            try await press("Save Place", in: window)
            try await close(try #require(popover(of: window)), of: window)
            #expect(model.fractalLibrary.places.map(\.name) == ["My Julia Set", "My Place"])
            #expect(marked(in: window).contains("My Place"))
            #expect(!marked(in: window).contains("Detail at 5× zoom"))
            try await press("Julia Sets", in: window)
            #expect(marked(in: window).contains("My Julia Set"))
        }
    }

    /// From the menu, which VoiceOver has as actions.
    private func choose(_ action: String, of label: String, in window: NSWindow) async throws {
        try button(label, in: window).perform(action)
        try await updateWindows(for: .milliseconds(400))
    }

    /// Also for one that isn't shown, without a change to the picture.
    @Test func menusChangeWhatWasSaved() async throws {
        let model = Model(page: .juliaSet)
        let id = addFormula("Five", to: model)
        _ = model.fractalLibrary.apply(.insert(formulas: [], places: [(0, SavedPlace(
            id: "a", name: "Sails", formulaID: .saved(id), c: Complex(re: 0.1, im: 0.2), part: nil
        ))]))
        model.explorer.open(model.fractalLibrary.fractalFormulas[0])
        try await withSidebar(model) { window in
            let set = model.explorer.largeSet
            try await choose("Rename…", of: "Sails", in: window)
            #expect(window.childWindows?.count { !$0.textFields.isEmpty } == 1)
            let popover = try #require(popover(of: window))
            try await type("Boats", into: try #require(popover.textFields.first), in: popover)
            try await close(popover, of: window)
            #expect(model.fractalLibrary.places.map(\.name) == ["Boats"] && model.explorer.largeSet == set)
            #expect(window.undoManager?.undoActionName == "Rename Julia Set")
            try await choose("Delete", of: "Boats", in: window)
            #expect(model.fractalLibrary.places.isEmpty)

            model.explorer.choose(.mandelbrot)
            try await press("Formula", in: window)
            try await press("Next Page", in: window)
            try await choose("Edit…", of: "Five", in: window)
            #expect(model.explorer.formula.id == .saved(id) && isShown("Delete Formula", in: window))
            try await press("Formulas", in: window)
            try await choose("Delete", of: "Five", in: window)
            #expect(model.fractalLibrary.formulas.isEmpty && model.explorer.formula.id == .mandelbrot)
        }
    }
}
