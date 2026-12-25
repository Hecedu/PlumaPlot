//
//  FractalSidebar.swift
//  PlumaPlot
//

import SwiftUI

/// Which set to explore and places to visit, the point of the Julia set, and the colors and detail.
struct FractalSidebar<Buttons: View>: View {
    @Binding var explorer: FractalExplorer
    /// The size of the large picture.
    let size: CGSize
    /// Go at the bottom.
    @ViewBuilder let buttons: Buttons
    /// The colors under the pointer.
    @State private var hoveredPalette: FractalPalette?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(spacing: 12) {
                        setPicker
                        gallery
                    }
                    section("Julia Set Point", note: "c in z² + c") {
                        FractalPointFields(explorer: $explorer, size: size)
                    }
                    section("Colors", note: (hoveredPalette ?? explorer.palette).name) { colors }
                    section("Detail", note: stepsNote) { detail }
                }
                .padding(12)
            }
            Divider()
            HStack {
                buttons
                Spacer()
            }
            .padding(12)
        }
        // There is no title bar to stay clear of, and the window's buttons are over the picture.
        .ignoresSafeArea(edges: .top)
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

    // MARK: Sections

    private var setPicker: some View {
        Picker("Set to Explore", selection: Binding {
            explorer.isJuliaLarge
        } set: { isJulia in
            if isJulia != explorer.isJuliaLarge { explorer.swap() }
        }) {
            Text("Mandelbrot Set").tag(false)
            Text("Julia Set").tag(true)
        }
        .pickerStyle(.segmented)
        .buttonSizing(.flexible)
        .labelsHidden()
    }

    /// Places of the large set.
    private var gallery: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 80), spacing: 10, alignment: .top)], spacing: 10
        ) {
            ForEach(explorer.isJuliaLarge ? FractalPlace.julia : FractalPlace.mandelbrot) { place in
                let isShown = explorer.isShowing(place, in: size)
                Button(place.name) { explorer.visit(place, in: size) }
                    .buttonStyle(PlaceStyle(
                        place: place, palette: explorer.palette, isShown: isShown
                    ))
                    .accessibilityAddTraits(isShown ? .isSelected : [])
            }
        }
    }

    /// All at once, to compare them. The name is next to the title.
    private var colors: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 36), spacing: 8)], spacing: 8) {
            ForEach(FractalPalette.all) { palette in
                let isSelected = explorer.palette == palette
                Button(palette.name) { explorer.palette = palette }
                    .buttonStyle(PaletteStyle(palette: palette, isSelected: isSelected))
                    .onHover { isHovered in
                        if isHovered {
                            hoveredPalette = palette
                        } else if hoveredPalette == palette {
                            hoveredPalette = nil
                        }
                    }
                    .help(palette.name)
                    // The style only shows the colors.
                    .accessibilityLabel(palette.name)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var stepsNote: String {
        "\(explorer.steps(for: explorer.viewport(in: size)).formatted()) steps"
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

/// A small picture of the place in the current colors, above its name.
private struct PlaceStyle: ButtonStyle {
    let place: FractalPlace
    let palette: FractalPalette
    let isShown: Bool
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 6) {
            GeometryReader { geometry in
                let viewport = place.viewport(in: geometry.size)
                FractalPicture(
                    set: place.set, viewport: viewport,
                    steps: FractalExplorer.steps(for: viewport), palette: palette
                )
            }
            .aspectRatio(4 / 3, contentMode: .fit)
            .accessibilityHidden(true)
            .modifier(Tile(
                cornerRadius: 8, isSelected: isShown, isHovered: isHovered,
                isPressed: configuration.isPressed
            ))
            configuration.label
                .font(.subheadline)
                .fontWeight(isShown ? .semibold : .regular)
                .lineLimit(1)
        }
        .contentShape(.rect)
        .onHover { isHovered = $0 }
    }
}

/// The colors from the outside of a set towards its edge.
private struct PaletteStyle: ButtonStyle {
    let palette: FractalPalette
    let isSelected: Bool
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        LinearGradient(
            colors: palette.stops.map { Color(hex: $0) }, startPoint: .leading, endPoint: .trailing
        )
        .frame(height: 24)
        .modifier(Tile(
            cornerRadius: 6, isSelected: isSelected, isHovered: isHovered,
            isPressed: configuration.isPressed
        ))
        .contentShape(.rect)
        .onHover { isHovered = $0 }
    }
}

/// Rounds something colorful to pick, and shows its state.
private struct Tile: ViewModifier {
    let cornerRadius: Double
    let isSelected: Bool
    let isHovered: Bool
    let isPressed: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        content
            .overlay(.white.opacity(isHovered ? 0.15 : 0))
            .overlay(.black.opacity(isPressed ? 0.3 : 0))
            .clipShape(shape)
            // It can be as dark or light as the sidebar.
            .overlay { shape.strokeBorder(.primary.opacity(0.2)) }
            // With a gap, to be seen next to any colors.
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: cornerRadius + 4)
                        .strokeBorder(.tint, lineWidth: 2)
                        .padding(-4)
                }
            }
    }
}

extension ShapeStyle where Self == Color {
    /// For small text. `secondary` has less than the contrast of 4.5 to 1 that it should have.
    static var note: Color { .primary.opacity(0.75) }
}

private extension Color {
    init(hex: Int) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

#Preview {
    @Previewable @State var explorer = FractalExplorer()
    FractalSidebar(explorer: $explorer, size: CGSize(width: 800, height: 600)) {}
        .frame(width: 300, height: 700)
}
