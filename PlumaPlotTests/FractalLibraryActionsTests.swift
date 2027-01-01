import SwiftUI
import Testing
@testable import PlumaPlot

@MainActor struct FractalLibraryActionsTests {
    private final class Model {
        var explorer = FractalExplorer()
        let library = FractalLibrary(defaults: TemporaryDefaults())
        let undoManager = UndoManager()
        var revealCount = 0
        let size = CGSize(width: 800, height: 600)

        var actions: FractalLibraryActions {
            FractalLibraryActions(
                library: library, explorer: Binding { self.explorer } set: { self.explorer = $0 },
                largePictureSize: size, undoManager: { self.undoManager }, onReveal: { self.revealCount += 1 }
            )
        }

        func zoom() {
            explorer.zoom(by: 5, around: CGPoint(x: 300, y: 200), in: size, glides: false)
        }

        /// From one that is typed.
        func addFormula(_ text: String) {
            actions.addFormula()
            guard var formula = library.formulas.last else { return }
            formula.text = text
            actions.apply(.updateFormula(formula))
        }
    }

    private let model = Model()

    /// From the one in use, and with its fields there to change it.
    @Test func formulaCanBeAdded() {
        model.explorer.choose(.newton)
        model.explorer.c = Complex(re: 0.5, im: 0.1)
        let set = model.explorer.largeSet, viewport = model.explorer.viewport(in: model.size)
        model.actions.addFormula()
        let id = model.library.formulas[0].id
        #expect(model.library.formulas == [SavedFormula(
            id: id, name: "My Formula", text: "(2z^3 + c)/(c - 1 + 3z^2)", start: "0",
            point: Complex(re: 0.5, im: 0.1)
        )])
        #expect(model.explorer.formula.id == .saved(id) && model.explorer.isFormulaEdited)
        #expect(model.explorer.largeSet.rule.program == set.rule.program)
        #expect(model.explorer.largeSet.c == set.c)
        #expect(model.explorer.viewport(in: model.size) == viewport)
        #expect(model.undoManager.undoActionName == "New Formula")
        model.undoManager.undo()
        #expect(model.library.formulas.isEmpty && model.explorer.formula.id == .newton)
        #expect(!model.explorer.isFormulaEdited && model.revealCount == 1)
        model.undoManager.redo()
        #expect(model.library.formulas.map(\.id) == [id] && model.explorer.formula.id == .saved(id))

        model.actions.addFormula()
        #expect(model.library.formulas.map(\.name) == ["My Formula", "My Formula 2"])
    }

    /// It is in the window anyway, but only one's own can be changed and have places.
    @Test func formulaOfAFileCanBeAdded() throws {
        let saved = SavedFormula(
            id: "mine", name: "Mine", text: "z^4 + c", start: "1/2", point: Complex(re: 0.5, im: 0.5)
        )
        var content = FractalExplorer.Content()
        content.savedFormulas = [saved]
        content.formulaID = .saved("mine")
        model.explorer = FractalExplorer(content, formulas: [], palettes: FractalPalette.all)
        model.zoom()
        #expect(!model.actions.isFormulaKept && !model.actions.canSavePlace)
        #expect(!model.actions.canSaveJuliaSet && model.actions.savePlace() == nil)
        // Something else changes.
        model.actions.apply(.insert(formulas: [(0, SavedFormula(
            id: "other", name: "Other", text: "z^5 + c", start: "0", point: saved.point
        ))], places: []))
        #expect(model.explorer.formula.id == .saved("mine"))

        let viewport = model.explorer.viewport(in: model.size)
        model.actions.addFormula()
        #expect(model.library.formulas.map(\.id) == ["other", "mine"] && model.library.formulas[1] == saved)
        #expect(model.explorer.viewport(in: model.size) == viewport && model.explorer.isFormulaEdited)
        #expect(model.actions.isFormulaKept && model.actions.canSavePlace)
        model.undoManager.undo()
        #expect(model.explorer.formula.id == .saved("mine") && !model.actions.isFormulaKept)
        model.undoManager.redo()
        model.actions.deleteFormula("mine")
        #expect(model.explorer.formula.id == .mandelbrot && model.explorer.fileFormulas.isEmpty)
    }

    @Test func placesCanBeSaved() throws {
        #expect(!model.actions.canSavePlace && model.actions.savePlace() == nil)
        model.explorer.visit(FractalPlace.mandelbrot[3], in: model.size)
        #expect(!model.actions.canSavePlace)
        model.zoom()
        #expect(model.actions.canSavePlace)
        let id = try #require(model.actions.savePlace())
        #expect(!model.actions.canSavePlace)
        #expect(model.library.places.map(\.name) == ["My Place"] && model.library.places[0].c == nil)
        model.zoom()
        _ = model.actions.savePlace()
        #expect(model.library.places.map(\.name) == ["My Place", "My Place 2"])
        model.explorer.swap()
        #expect(!model.actions.canSavePlace)

        model.explorer.formulaTab = .sets
        model.actions.deletePlace(id)
        #expect(model.library.places.map(\.name) == ["My Place 2"])
        #expect(model.undoManager.undoActionName == "Delete Place")
        model.undoManager.undo()
        #expect(model.library.places.map(\.name) == ["My Place", "My Place 2"])
        #expect(model.explorer.formulaTab == .places && model.explorer.isJuliaLarge)
    }

    @Test func juliaSetsCanBeSaved() throws {
        #expect(!model.actions.canSaveJuliaSet && model.actions.saveJuliaSet() == nil)
        model.explorer.c = Complex(re: 0.1, im: 0.2)
        let id = try #require(model.actions.saveJuliaSet())
        #expect(!model.actions.canSaveJuliaSet && !model.explorer.isJuliaLarge)
        let set = try #require(model.library.juliaSets(of: .mandelbrot).first)
        #expect(set.name == "My Julia Set" && model.explorer.isUsingJuliaSet(of: set) && set.id == id)
        // Only for its own formula.
        model.explorer.choose(.cubic)
        model.explorer.c = Complex(re: 0.1, im: 0.2)
        #expect(model.actions.canSaveJuliaSet)
    }

    /// Without the set, the place would be hard to find again.
    @Test func placeTakesItsJuliaSetAlong() throws {
        model.explorer.c = Complex(re: 0.1, im: 0.2)
        #expect(!model.actions.canSaveJuliaPlace)
        model.explorer.swap()
        #expect(!model.actions.canSaveJuliaPlace)
        model.zoom()
        let id = try #require(model.actions.saveJuliaPlace())
        #expect(model.library.places.map(\.name) == ["My Julia Set", "My Place"])
        #expect(model.library.places[1].id == id && !model.actions.canSaveJuliaPlace)
        model.undoManager.undo()
        #expect(model.library.places.isEmpty && model.explorer.juliaTab == .places)
        model.undoManager.redo()
        #expect(model.library.places.count == 2)

        // Both go, and come back together.
        model.actions.deletePlace(model.library.places[0].id)
        #expect(model.library.places.isEmpty && model.undoManager.undoActionName == "Delete Julia Set")
        model.undoManager.undo()
        #expect(model.library.places.count == 2)

        // One that comes with the app is there anyway.
        model.explorer.visit(FractalPlace.julia[1], in: model.size)
        model.zoom()
        _ = model.actions.saveJuliaPlace()
        #expect(model.library.places.map(\.name) == ["My Julia Set", "My Place", "My Place"])
    }

    @Test func foundPlaceCanBeSaved() {
        let set = FractalPlace.julia[1].set
        let part = FractalPlace.Part(center: Complex(re: 0.1, im: 0.1), width: 0.2)
        model.explorer.visit(FractalPlace(name: "20×", set: set, part: part), in: model.size)
        #expect(model.actions.canSaveJuliaPlace)
        _ = model.actions.saveJuliaPlace()
        #expect(model.library.places.map(\.part) == [part] && !model.actions.canSaveJuliaPlace)
    }

    @Test func deletedFormulaComesBack() {
        model.explorer.choose(.tricorn)
        model.addFormula("z^5 + c")
        let id = model.library.formulas[0].id
        model.zoom()
        _ = model.actions.savePlace()
        let viewport = model.explorer.viewport(in: model.size)
        model.actions.deleteFormula(id)
        #expect(model.library.formulas.isEmpty && model.library.places.isEmpty)
        #expect(model.explorer.formula.id == .tricorn)
        model.undoManager.undo()
        #expect(model.library.places.count == 1 && model.explorer.formula.id == .saved(id))
        #expect(model.explorer.viewport(in: model.size) == viewport)
        model.undoManager.redo()
        #expect(model.library.formulas.isEmpty && model.explorer.formula.id == .tricorn)
        model.undoManager.undo()

        // Another one than that in use.
        model.explorer.choose(.cubic)
        model.actions.deleteFormula(id)
        model.undoManager.undo()
        #expect(model.library.formulas.count == 1 && model.explorer.formula.id == .cubic)
        model.actions.edit(id)
        #expect(model.explorer.formula.id == .saved(id) && model.explorer.isFormulaEdited)
    }

    /// What was changed can be seen, whichever page of the sidebar was open.
    @Test func changesOpenTheirPage() throws {
        func expectPage(_ page: FractalExplorer.SidebarPage, after change: () -> Void) {
            for other in FractalExplorer.SidebarPage.allCases where other != page {
                model.explorer.sidebarPage = other
                change()
                #expect(model.explorer.sidebarPage == page)
                // Undone, redone and undone again, to start over.
                for step in [model.undoManager.undo, model.undoManager.redo, model.undoManager.undo] {
                    model.explorer.sidebarPage = other
                    step()
                    #expect(model.explorer.sidebarPage == page)
                }
            }
        }
        expectPage(.formula) { model.actions.addFormula() }
        model.zoom()
        expectPage(.formula) { model.actions.saveShownPlace() }
        model.explorer.c = Complex(re: 0.1, im: 0.2)
        expectPage(.juliaSet) { model.actions.saveShownJuliaSet() }
        model.explorer.swap()
        model.zoom()
        expectPage(.juliaSet) { model.actions.saveShownPlace() }

        model.addFormula("z^5 + c")
        model.explorer.sidebarPage = .style
        model.actions.edit(model.library.formulas[0].id)
        #expect(model.explorer.sidebarPage == .formula)
    }

    /// Its formula is gone, so it would never be seen, but would come back with every start.
    @Test func placeWithoutItsFormulaStaysGone() {
        model.addFormula("z^5 + c")
        model.zoom()
        _ = model.actions.savePlace()
        model.actions.deletePlace(model.library.places[0].id)
        // In another window.
        _ = model.library.apply(.remove([model.library.formulas[0].id]))
        model.undoManager.undo()
        #expect(model.library.places.isEmpty && model.library.formulas.isEmpty)
    }
}
