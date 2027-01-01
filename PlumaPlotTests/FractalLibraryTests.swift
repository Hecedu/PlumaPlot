import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

@MainActor struct FractalLibraryTests {
    /// Not those of the app, which are the user's.
    private let defaults = TemporaryDefaults()
    private var library: FractalLibrary { FractalLibrary(defaults: defaults) }
    private let size = CGSize(width: 800, height: 600)
    private let rabbit = Complex(re: -0.123, im: 0.745)
    private let part = FractalPlace.Part(center: Complex(re: -0.75, im: 0.1), width: 1e-3)

    private func formula(
        _ id: String, _ name: String = "Mine", _ text: String = "c cos(z)", start: String = "1/2"
    ) -> SavedFormula {
        SavedFormula(id: id, name: name, text: text, start: start, point: Complex(re: 0.5, im: -1))
    }

    private func place(
        _ id: String, in formula: FractalFormula.ID = .mandelbrot, c: Complex? = nil,
        part: FractalPlace.Part? = nil
    ) -> SavedPlace {
        SavedPlace(id: id, name: "Place \(id)", formulaID: formula, c: c, part: part)
    }

    private func insert(
        _ formulas: [SavedFormula] = [], _ places: [SavedPlace] = []
    ) -> FractalLibraryChange {
        .insert(
            formulas: formulas.enumerated().map { ($0, $1) }, places: places.enumerated().map { ($0, $1) }
        )
    }

    // MARK: Saving

    @Test func placesKeepTheirAngle() throws {
        var explorer = FractalExplorer()
        explorer.changeViewport(in: size) { $0.turn(to: -0.8) }
        let turned = explorer.capturePart(in: size)
        #expect(turned.angle == -0.8)
        _ = library.apply(insert([], [place("a", part: turned), place("b", part: part)]))
        let places = library.places(in: .mandelbrot)
        #expect(places.map(\.part) == [turned, part])
        #expect(places.map { $0.viewport(in: size).angle } == [-0.8, 0])
        explorer.goHome(in: size)
        #expect(!explorer.isShowing(places[0], in: size))
        explorer.visit(places[0], in: size)
        #expect(explorer.isShowing(places[0], in: size) && explorer.viewport(in: size).angle == -0.8)

        // Those from before have none.
        let saved = try #require(defaults.array(forKey: FractalLibrary.placesKey) as? [[String: Any]])
        #expect(saved.map { $0["angle"] as? Double } == [-0.8, nil])
    }

    @Test func everythingIsThereTheNextTime() throws {
        let first = library
        #expect(first.formulas.isEmpty && first.places.isEmpty)
        let places = [
            place("a", part: part), place("b", in: .burningShip, c: rabbit),
            place("c", in: .saved("f"), c: rabbit, part: part), place("d", in: .tricorn, part: part),
            place("e", in: .cubic, part: part), place("g", in: .quartic, part: part),
        ]
        _ = first.apply(insert([formula("f")], places))
        let next = library
        #expect(next.formulas == [formula("f")] && next.places == places)

        let fractal = try #require(next.fractalFormulas.first)
        #expect(fractal.id == .saved("f") && fractal.name == "Mine" && fractal.text == "c cos(z)")
        #expect(fractal.rule.start == Complex(re: 0.5, im: 0))
        #expect(fractal.firstPoint == Complex(re: 0.5, im: -1))
        #expect(fractal.places.map(\.name) == ["Whole Set"] && fractal.juliaPlaces.isEmpty)

        #expect(next.places(in: .mandelbrot).map(\.id) == ["a"])
        #expect(next.places(in: .mandelbrot)[0].set == .mandelbrot)
        #expect(next.places(in: fractal).isEmpty && next.juliaSets(of: fractal).isEmpty)
        #expect(next.juliaPlaces(in: fractal, c: rabbit).map(\.set) == [.julia(fractal.rule, c: rabbit)])
        #expect(next.juliaPlaces(in: fractal, c: .zero).isEmpty)
        #expect(next.juliaSets(of: FractalFormula.famous[3]).map(\.id) == ["b"])
    }

    @Test func damagedOnesAreSkipped() {
        let formula: [String: Any] = [
            "id": "f", "name": "Good", "text": "z^2 + c", "start": "0", "point": [0.0, 1.0],
        ]
        func changed(_ item: [String: Any], _ key: String, _ value: Any?) -> [String: Any] {
            var item = item
            item["id"] = UUID().uuidString
            item[key] = value
            return item
        }
        defaults.set([
            formula, "text", 5, changed(formula, "text", "z^"), changed(formula, "text", "c"),
            changed(formula, "start", "z"), changed(formula, "name", " "), changed(formula, "point", [1.0]),
            changed(formula, "point", [1.0, Double.nan]), changed(formula, "text", nil), formula,
        ] as [Any], forKey: FractalLibrary.formulasKey)
        let place: [String: Any] = [
            "id": "p", "name": "Good", "formula": "f", "c": [0.0, 1.0], "center": [0.0, 0.0], "width": 0.1,
        ]
        var noPart = changed(place, "width", nil)
        noPart["center"] = nil
        defaults.set([
            place, "text", noPart, changed(place, "c", nil), changed(place, "width", 0.0),
            changed(place, "width", -1.0), changed(place, "width", nil), changed(place, "center", nil),
            changed(place, "center", "text"), changed(place, "c", [1.0]), changed(noPart, "c", nil),
            changed(place, "name", ""), changed(place, "formula", "gone"),
            changed(place, "formula", "custom"), changed(place, "formula", nil), place,
        ] as [Any], forKey: FractalLibrary.placesKey)
        #expect(library.formulas.map(\.name) == ["Good"])
        #expect(library.places.count == 3 && library.places[0].id == "p")
        #expect(library.places[1].isJuliaSet && library.places[2].c == nil)

        defaults.set("text", forKey: FractalLibrary.formulasKey)
        #expect(library.formulas.isEmpty && library.places.isEmpty)
    }

    // MARK: Changes

    @Test func changesCanBeReversed() {
        let library = library
        _ = library.apply(insert(
            [formula("f"), formula("g")], [place("a", part: part), place("b", in: .saved("f"), part: part)]
        ))
        var renamed = formula("f", "New")
        renamed.text = "z^3 + c"
        for change: FractalLibraryChange in [
            insert([formula("h")], [place("c", in: .saved("h"), c: rabbit)]), .remove(["f"]),
            .remove(["a"]), .updateFormula(renamed), .renamePlace("a", "New"),
        ] {
            let formulas = library.formulas, places = library.places
            let reverse = library.apply(change)
            #expect(library.formulas != formulas || library.places != places)
            #expect(library.fractalFormulas.map(\.name) == library.formulas.map(\.name))
            #expect(self.library.formulas == library.formulas && self.library.places == library.places)
            _ = reverse.flatMap(library.apply)
            #expect(library.formulas == formulas && library.places == places)
        }
    }

    @Test func nothingToChange() {
        let library = library
        _ = library.apply(insert([formula("f")], [place("a", part: part)]))
        for change: FractalLibraryChange in [
            insert([formula("f")], [place("a", part: part)]), .remove(["x"]), .updateFormula(formula("f")),
            .updateFormula(formula("x")), .updateFormula(formula("f", " ")),
            .updateFormula(formula("f", "Mine", "z^")), .updateFormula(formula("f", start: "z")),
            .renamePlace("a", " "), .renamePlace("a", "Place a"), .renamePlace("x", "New"),
            // Its formula was deleted in another window in the meantime.
            insert([], [place("b", in: .saved("x"), part: part)]),
        ] {
            #expect(library.apply(change) == nil)
        }
        #expect(library.formulas == [formula("f")] && library.places == [place("a", part: part)])
    }

    @Test func whatIsInsideGoesAlong() {
        let library = library, other = Complex(re: 0, im: 1)
        let places = [
            place("set", c: rabbit), place("inside", c: rabbit, part: part), place("place", part: part),
            place("other set", c: other), place("inside other", c: other, part: part),
            place("other formula", in: .tricorn, c: rabbit, part: part),
            place("saved formula", in: .saved("f"), c: rabbit), place("in it", in: .saved("f"), part: part),
        ]
        _ = library.apply(insert([formula("f")], places))
        let reverse = library.apply(.remove(["set"]))
        #expect(library.places.map(\.id) == places.map(\.id).filter { $0 != "set" && $0 != "inside" })
        _ = library.apply(.remove(["f"]))
        #expect(library.places.map(\.id) == ["place", "other set", "inside other", "other formula"])
        _ = library.apply(.remove(["inside other"]))
        #expect(library.places.map(\.id) == ["place", "other set", "other formula"])
        _ = reverse.flatMap(library.apply)
        #expect(library.places.map(\.id).prefix(3) == ["set", "inside", "place"])
    }

    @Test func namesAreNumbered() {
        #expect("My Place".madeUnique(among: ["Bay"]) == "My Place")
        #expect("My Place".madeUnique(among: ["My Place", "My Place 2"]) == "My Place 3")
    }

    // MARK: Exploring

    /// Without a change to the picture, whichever set is large.
    @Test(arguments: [false, true]) func copyGoesOnFromWhatIsShown(isJuliaLarge: Bool) throws {
        var explorer = FractalExplorer()
        explorer.choose(.cubic)
        if isJuliaLarge { explorer.swap() }
        explorer.c = rabbit
        // Not moved, as the whole set of a copy is another part of the plane.
        let viewport = explorer.viewport(in: size), jumps = explorer.jumpCount
        let copy = try FractalFormula.saved(formula("f", "Mine", "z^3 + c", start: "0"))
        explorer.adopt(copy, in: size)
        #expect(explorer.formula.id == .saved("f") && explorer.isJuliaLarge == isJuliaLarge)
        #expect(explorer.c == rabbit && explorer.viewport(in: size) == viewport)
        #expect(explorer.jumpCount == jumps)

        // Found again as it was left.
        explorer.choose(.tricorn)
        explorer.open(copy)
        if isJuliaLarge { explorer.swap() }
        #expect(explorer.c == rabbit && explorer.viewport(in: size) == viewport)
    }

    /// Also with where z starts, which may not be 0.
    @Test func openedFormulaStartsWithItsPoint() throws {
        var explorer = FractalExplorer()
        let saved = try FractalFormula.saved(formula("f"))
        explorer.open(saved)
        #expect(explorer.c == Complex(re: 0.5, im: -1) && !explorer.isJuliaLarge)
        #expect(explorer.isShowing(saved.places[0], in: size))
    }

    /// As when it is deleted in another window.
    @Test func formulaInUseCanGoAway() throws {
        var explorer = FractalExplorer()
        let saved = try FractalFormula.saved(formula("f"))
        explorer.choose(.quartic)
        explorer.open(saved)
        explorer.isFormulaEdited = true
        explorer.swap()
        let changed = try FractalFormula.saved(formula("f", "New", "z^3 + c"))
        explorer.updateFormulas(from: [changed])
        #expect(explorer.formula.name == "New" && explorer.isFormulaEdited && explorer.isJuliaLarge)
        #expect(explorer.largeSet == .julia(changed.rule, c: explorer.c))
        explorer.updateFormulas(from: [])
        #expect(explorer.formula.id == .quartic && !explorer.isFormulaEdited && !explorer.isJuliaLarge)
    }

    /// At any zoom, for either set, and with the sidebar closed since the picture was moved.
    @Test(arguments: [1.0, 7, 1e5, 1e20], [false, true])
    func placeOpensAtWhatWasInView(zoom: Double, isJuliaLarge: Bool) {
        var explorer = FractalExplorer()
        let whole = CGSize(width: 1100, height: 600)
        if isJuliaLarge { explorer.swap() }
        explorer.zoom(by: zoom, around: CGPoint(x: 210, y: 333), in: size, glides: false)
        let center = explorer.viewport(in: size).center

        let part = explorer.capturePart(in: whole)
        let viewport = explorer.viewport(in: whole)
        #expect(viewport.center == center)
        // All of what is in view now.
        #expect(part.width == 1100 / viewport.scale)
        let place = FractalPlace(name: "Mine", set: explorer.largeSet, part: part)
        #expect(explorer.isShowing(place, in: whole))
        #expect(explorer.capturePart(in: whole) == part)
        explorer.goHome(in: whole)
        #expect(!explorer.isShowing(place, in: whole))
        explorer.visit(place, in: whole)
        let opened = explorer.viewport(in: whole)
        #expect(opened.center == viewport.center && abs(opened.scale / viewport.scale - 1) < 1e-12)
    }
}
