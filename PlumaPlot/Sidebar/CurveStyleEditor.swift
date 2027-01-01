//
//  CurveStyleEditor.swift
//  PlumaPlot
//

import SwiftUI

extension EnvironmentValues {
    /// Whether the surfaces of the 3D graph have lines to choose a style for.
    @Entry var isSurfaceGridShown = true
}

/// Only has half points, but no marks for them, as a slider with steps would.
struct ThicknessSlider: View {
    let title: String
    @Binding var thickness: Double

    var body: some View {
        Slider(
            value: Binding { thickness } set: { thickness = ($0 * 2).rounded() / 2 },
            in: PlottedFunction.thicknessRange
        ) {
            Text(title)
        }
        .labelsHidden()
    }
}

/// The settings for how a function looks on the graph.
struct CurveStyleEditor: View {
    @Binding var function: PlottedFunction
    /// Opens the color panel, which stays open after this is gone.
    let onChooseColor: () -> Void
    /// Called when this goes away if something changed, with how it was before.
    let onChange: (CurveStyle) -> Void
    @State private var oldStyle: CurveStyle?
    @Environment(\.isSurfaceGridShown) private var isSurfaceGridShown

    var body: some View {
        let hasHiddenLines = function.isSurface && !isSurfaceGridShown
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                ForEach(PlottedFunction.palette.indices, id: \.self) { index in
                    let (name, color) = PlottedFunction.palette[index]
                    let isSelected = function.customColor == nil && function.colorIndex == index
                    swatch(name, isSelected: isSelected) {
                        function.colorIndex = index
                    } content: {
                        Circle().fill(color)
                    }
                }
                swatch(
                    "Other Color…", isSelected: function.customColor != nil, action: onChooseColor
                ) {
                    Circle().fill(.angularGradient(
                        colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red],
                        center: .center, startAngle: .zero, endAngle: .degrees(360)
                    ))
                    if let color = function.customColor { Circle().fill(color).padding(4) }
                }
            }

            VStack(spacing: 4) {
                HStack {
                    Text("Thickness")
                    Spacer()
                    Text("\(function.thickness, format: .number) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .accessibilityHidden(true)
                ThicknessSlider(title: "Thickness", thickness: $function.thickness)
            }
            // The points of a table are still shown.
            .disabled(hasHiddenLines && function.spacePoints.isEmpty)

            if !function.lineStyles.isEmpty {
                Picker("Style", selection: $function.lineStyle) {
                    ForEach(function.lineStyles, id: \.self) { Text($0.rawValue) }
                }
                .segmentedPicker()
                .buttonSizing(.flexible)
                .labelsHidden()
                .disabled(hasHiddenLines)
            }

            if hasHiddenLines {
                Text("Lines on surfaces are hidden. To show them, choose View > 3D View > Surface Grid.")
                    .formNote(in: .secondary)
            }
        }
        // Not the one for math, which the popover gets from the row
        .font(.body)
        .padding(16)
        .frame(width: 276)
        .onAppear { oldStyle = function.style }
        .onDisappear {
            if let oldStyle, oldStyle != function.style { onChange(oldStyle) }
        }
    }

    private func swatch(
        _ name: String, isSelected: Bool, action: @escaping () -> Void,
        @ViewBuilder content: () -> some View
    ) -> some View {
        Button(action: action) {
            ZStack(content: content)
                .frame(width: 20, height: 20)
                .overlay {
                    if isSelected { Circle().stroke(.primary, lineWidth: 2).padding(-3) }
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The color panel of the system, for one function or color of a palette at a time.
///
/// SwiftUI's `ColorPicker` stops working when it goes away, and a popover closes as soon as the
/// panel is clicked.
final class ColorPanel: NSObject {
    static let shared = ColorPanel()

    private var onChange: (Color) -> Void = { _ in }
    /// Counts how often it was opened.
    private var session = 0

    /// Returns a number to close it with.
    @discardableResult
    func open(with color: Color, onChange: @escaping (Color) -> Void) -> Int {
        let panel = NSColorPanel.shared
        // Not reported as a change to the function it was open for before.
        self.onChange = { _ in }
        panel.showsAlpha = false
        panel.color = NSColor(color)
        self.onChange = onChange
        panel.setTarget(self)
        panel.setAction(#selector(change))
        panel.orderFront(nil)
        session += 1
        return session
    }

    /// Unless it has been opened for something else since.
    func close(_ session: Int) {
        guard session == self.session else { return }
        onChange = { _ in }
        NSColorPanel.shared.close()
    }

    @objc func change(_ panel: NSColorPanel) {
        onChange(Color(nsColor: panel.color))
    }
}

/// Goes on top of a view to notice secondary clicks. Other clicks go through to the view.
struct SecondaryClickArea: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> ClickView {
        ClickView()
    }

    func updateNSView(_ view: ClickView, context: Context) {
        view.action = action
    }

    final class ClickView: NSView {
        var action: () -> Void = {}

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            let isSecondary = event.type == .rightMouseDown
                || event.type == .leftMouseDown && event.modifierFlags.contains(.control)
            return isSecondary ? super.hitTest(point) : nil
        }

        /// Also when the window isn't active yet, like buttons.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func rightMouseDown(with event: NSEvent) { action() }
        // With the Control key
        override func mouseDown(with event: NSEvent) { action() }
    }
}

#Preview {
    @Previewable @State var function = PlottedFunction(colorIndex: 0)
    CurveStyleEditor(function: $function, onChooseColor: {}, onChange: { _ in })
}
