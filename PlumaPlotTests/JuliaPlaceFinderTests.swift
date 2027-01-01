import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

struct JuliaPlaceFinderTests {
    private func julia(_ re: Double, _ im: Double) -> FractalSet { .julia(c: Complex(re: re, im: im)) }

    /// Rabbit, Siegel Disk, Galaxies, Swirls, and a point that isn't in the gallery.
    @Test(arguments: [(-0.123, 0.745), (-0.390541, -0.586788), (-0.8, 0.156), (0.285, 0.01), (-0.62, 0.43)])
    func detailedSetsHavePlacesAtEachZoom(re: Double, im: Double) async throws {
        let set = julia(re, im)
        let places = await JuliaPlaceFinder.places(in: set)
        #expect(places.map(\.name) == ["5×", "20×", "100×", "500×", "\(2500.formatted())×"])
        #expect(places.allSatisfy { $0.set == set && $0.explanation != nil })
        let widths = places.compactMap { $0.part?.width }
        #expect(widths == [0.8, 0.2, 0.04, 0.008, 0.0016])
        for place in places {
            // Something to see at the size of a thumbnail.
            let times = place.escapeTimes(in: CGSize(width: 84, height: 63))
            #expect(Set(times.compactMap { $0.map(Int.init) }).count > 5, "\(place.name)")
        }
        // The other side is the same turned around, so it doesn't count as another place.
        let centers = places.compactMap { $0.part?.center }
        for (index, a) in centers.enumerated() {
            for b in centers[..<index] {
                #expect(hypot(a.re - b.re, a.im - b.im) > 0.1 && hypot(a.re + b.re, a.im + b.im) > 0.1)
            }
        }
    }

    @Test func sameSetHasTheSamePlaces() async {
        let set = julia(-0.8, 0.156)
        let parts = await JuliaPlaceFinder.places(in: set).map(\.part)
        #expect(!parts.isEmpty)
        #expect(await JuliaPlaceFinder.places(in: set).map(\.part) == parts)
    }

    @Test func smoothSetsHaveFewPlacesOrNone() async {
        // A disc, one that is almost one, and nothing at all.
        #expect(await JuliaPlaceFinder.places(in: julia(0, 0)).isEmpty)
        #expect(await JuliaPlaceFinder.places(in: julia(3.0 / 16, 0)).count < 3)
        #expect(await JuliaPlaceFinder.places(in: julia(1e300, -1e300)).isEmpty)
    }

    @Test(arguments: FractalFormula.famous) func otherFormulasHavePlaces(formula: FractalFormula) async {
        #expect(await JuliaPlaceFinder.places(in: formula.juliaPlaces[3].set).count >= 4)
    }

    /// While the point is dragged, no search is worth finishing.
    @Test func searchCanBeCancelled() async {
        let set = julia(-0.123, 0.745)
        let search = Task { await JuliaPlaceFinder.places(in: set) }
        search.cancel()
        #expect(await search.value.isEmpty)
    }
}
