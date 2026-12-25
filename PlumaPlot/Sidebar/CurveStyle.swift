//
//  CurveStyle.swift
//  PlumaPlot
//

import AppKit
import SwiftUI

/// The settings for how a function looks on the graph.
struct CurveStyleEditor: View {
    @Binding var function: PlottedFunction
    /// Opens the color panel, which stays open after this is gone.
    let onChooseColor: () -> Void
    /// Called when this goes away if something changed, with how it was before.
    let onChange: (CurveStyle) -> Void
    @State private var oldStyle: CurveStyle?

    var body: some View {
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
                // Rounds by itself, as a slider with steps draws a mark for each.
                Slider(
                    value: Binding { function.thickness } set: {
                        function.thickness = ($0 * 2).rounded() / 2
                    },
                    in: PlottedFunction.thicknesses
                ) {
                    Text("Thickness")
                }
                .labelsHidden()
            }

            if !function.lineStyles.isEmpty {
                Picker("Style", selection: $function.lineStyle) {
                    ForEach(function.lineStyles, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .buttonSizing(.flexible)
                .labelsHidden()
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

/// The color panel of the system, for one function at a time.
///
/// SwiftUI's `ColorPicker` stops working when it goes away, and a popover closes as soon as the
/// panel is clicked.
final class ColorPanel: NSObject {
    static let shared = ColorPanel()

    private var onChange: (Color) -> Void = { _ in }

    func open(with color: Color, onChange: @escaping (Color) -> Void) {
        let panel = NSColorPanel.shared
        // Not reported as a change to the function it was open for before.
        self.onChange = { _ in }
        panel.showsAlpha = false
        panel.color = NSColor(color)
        self.onChange = onChange
        panel.setTarget(self)
        panel.setAction(#selector(change))
        panel.orderFront(nil)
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
