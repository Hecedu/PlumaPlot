//
//  ExportSheet.swift
//  PlumaPlot
//

import SwiftUI

/// Asks what to export, in front of a window. Tests know it by its type.
final class ExportWindow: NSWindow {
    private static let size = NSSize(width: 980, height: 760)

    convenience init(model: ExportModel, onEnd: @escaping (Bool) -> Void) {
        let controller = NSHostingController(rootView: ExportSheet(model: model, onEnd: onEnd))
        // Otherwise it couldn't be made larger to see more of the picture.
        controller.sizingOptions = .minSize
        self.init(contentViewController: controller)
        styleMask = [.titled, .resizable]
        title = "Export"
        setContentSize(Self.size)
        isReleasedWhenClosed = false
    }

    /// Returns whether to go on to where to save it.
    static func choose(_ model: ExportModel, in parent: NSWindow) async -> Bool {
        weak var sheet: ExportWindow?
        let window = ExportWindow(model: model) { [weak parent] isDone in
            guard let sheet else { return }
            parent?.endSheet(sheet, returnCode: isDone ? .OK : .cancel)
        }
        sheet = window
        return await parent.beginSheet(window) == .OK
    }
}

/// The picture on the left, and everything there is to choose on the right.
struct ExportSheet: View {
    @Bindable var model: ExportModel
    let onEnd: (Bool) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(spacing: 14) {
                    ExportPreview(model: model)
                    previewControls
                }
                .padding(20)
                .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                .background(.quinary)
                Divider()
                // Just enough for the choices of Orientation and Guides to fit next to their titles.
                ExportOptionsView(model: model).frame(width: 342)
            }
            Divider()
            HStack(spacing: 12) {
                Spacer()
                Button("Cancel", role: .cancel) { onEnd(false) }
                    .keyboardShortcut(.cancelAction)
                Button("Export…") { onEnd(true) }
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .padding(16)
        }
        .frame(minWidth: 760, minHeight: 520)
    }

    private var previewControls: some View {
        HStack(spacing: 12) {
            ZoomControls(
                onZoom: { model.zoom(by: $0) }, onHome: { model.reset() }, homeHelp: "Show what the window shows",
                hasOwnShortcuts: true
            )
            if model.angle != nil { RotateControls { model.rotate($0) } }
            if model.scene.mode == .space {
                Picker("Drag to", selection: $model.movesCube) {
                    Text("Turn").tag(false)
                    Text("Move").tag(true)
                }
                .segmentedPicker()
                .fixedSize()
                .help("What dragging the preview does. Hold ⇧ for the other one.")
            }
            Spacer(minLength: 0)
            let pixels = model.options.size.pixels(for: model.framing.layout)
            if model.choices.hasSize(model.options.format) {
                Text("\(Int(pixels.width)) × \(Int(pixels.height)) pixels")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .disabled(!model.isPicture)
    }
}

/// Controls that something doesn't have are dimmed, so that the others stay in place.
struct ExportOptionsView: View {
    @Bindable var model: ExportModel

    var body: some View {
        let choices = model.choices, options = model.options
        Form {
            Section {
                Picker("Format", selection: $model.options.format) {
                    ForEach(choices.formats, id: \.self) { Text($0.title) }
                }
                Group {
                    shapePicker
                    if options.shape == .custom { customFields }
                    orientationPicker
                    sizePicker
                    if choices.mode != .fractal {
                        Picker("Appearance", selection: $model.options.isDark) {
                            Text("Light").tag(false)
                            Text("Dark").tag(true)
                        }
                        .segmentedPicker()
                    }
                    Toggle("Grid and numbers", isOn: $model.isGridShown)
                }
                .disabled(!model.isPicture)
            } footer: {
                let note = model.isPicture && model.framing.layout.hasCoveredParts ? options.shape.note : nil
                Text(note ?? choices.note(on: options.format)).formNote(in: .secondary)
            }

            Section {
                Picker("Align", selection: $model.subjectKind) {
                    ForEach(model.framing.subjects.map(\.kind), id: \.self) { Text($0.title) }
                }
                .help("What to place in the picture")
                alignmentPicker("Horizontal", selection: $model.horizontal, [
                    (.left, "Align Left", "align.horizontal.left"),
                    (.center, "Center Horizontally", "align.horizontal.center"),
                    (.right, "Align Right", "align.horizontal.right"),
                ])
                alignmentPicker("Vertical", selection: $model.vertical, [
                    (.top, "Align Top", "align.vertical.top"),
                    (.center, "Center Vertically", "align.vertical.center"),
                    (.bottom, "Align Bottom", "align.vertical.bottom"),
                ])
                Picker("Zoom", selection: $model.fit) {
                    Text("Fit").tag(PictureFraming.Fit?.some(.whole)).help("Show all of it")
                    Text("Fill").tag(PictureFraming.Fit?.some(.filled)).help("Leave no space around it")
                }
                .segmentedPicker()
                .disabled(model.framing.subject.isPoint)
                LabeledContent("Margin") {
                    HStack(spacing: 8) {
                        Slider(value: $model.margin, in: PictureFraming.marginRange) { Text("Margin") }
                            .labelsHidden()
                            .accessibilityValue(model.margin.formatted(.percent.precision(.fractionLength(0))))
                        Text(model.margin, format: .percent.precision(.fractionLength(0)))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 34, alignment: .trailing)
                            .accessibilityHidden(true)
                    }
                }
                .disabled(!model.framing.hasMargin)
            } header: {
                Text("Placement")
            } footer: {
                Text(
                    (choices.mode == .space ? "Or hold ⇧ and drag the cube." : "Or drag the picture.")
                        + " It snaps into place unless you hold ⌘."
                        + (choices.mode == .fractal ? " Twist with two fingers to turn it." : "")
                )
                .formNote(in: .secondary)
            }
            .disabled(!model.isPicture)

            Section("Preview Only") {
                Picker("Guides", selection: $model.guides) {
                    ForEach(ExportModel.Guides.allCases, id: \.self) { Text($0.title) }
                }
                .segmentedPicker()
                Toggle("Covered parts", isOn: $model.areCoveredPartsShown)
                    .disabled(!model.framing.layout.hasCoveredParts)
            }
            .disabled(!model.isPicture)
        }
        .formStyle(.grouped)
        .controlSize(.regular)
    }

    // MARK: Shape

    private var shapePicker: some View {
        Picker("Shape", selection: $model.options.shape) {
            title(of: .window)
            ForEach(PictureShape.groups) { group in
                Section(group.title) { ForEach(group.shapes, id: \.self) { title(of: $0) } }
            }
            Divider()
            title(of: .custom)
        }
    }

    private var orientationPicker: some View {
        Picker("Orientation", selection: $model.isPortrait) {
            Text("Portrait").tag(true)
            Text("Landscape").tag(false)
        }
        .segmentedPicker()
        .disabled(!model.options.shape.canSwapSides)
    }

    private var sizePicker: some View {
        Picker("Size", selection: $model.options.size) {
            ForEach(ExportSize.allCases, id: \.self) { size in
                let pixels = size.pixels(for: model.framing.layout)
                Text("\(size.title) (\(Int(pixels.width)) × \(Int(pixels.height)))")
            }
        }
        .disabled(!model.choices.hasSize(model.options.format))
    }

    private func title(of shape: PictureShape) -> some View {
        Text(shape.ratio.map { "\(shape.title) (\($0))" } ?? shape.title).tag(shape)
    }

    private var customFields: some View {
        LabeledContent("Pixels") {
            HStack(spacing: 6) {
                PixelField(title: "Width", value: $model.options.customPixels.width)
                Text("×").accessibilityHidden(true)
                PixelField(title: "Height", value: $model.options.customPixels.height)
            }
        }
    }

    // MARK: Placement

    private func alignmentPicker<Alignment: Hashable>(
        _ title: String, selection: Binding<Alignment?>,
        _ choices: [(alignment: Alignment, title: String, symbol: String)]
    ) -> some View {
        Picker(title, selection: selection) {
            ForEach(choices, id: \.alignment) { choice in
                Label(choice.title, systemImage: choice.symbol)
                    .labelStyle(.iconOnly).help(choice.title).tag(Alignment?.some(choice.alignment))
            }
        }
        .segmentedPicker()
    }
}

/// A side of the picture. Follows while typing, as soon as it is a size that a picture can have.
private struct PixelField: View {
    let title: String
    @Binding var value: CGFloat
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(title, text: $text, prompt: Text(title))
            .borderedField(label: "\(title) in pixels")
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .frame(width: 64)
            .help("\(title), from \(Int(PictureLayout.customSideRange.lowerBound)) to "
                + "\(Int(PictureLayout.customSideRange.upperBound)) pixels")
            .focused($isFocused)
            .onChange(of: text) {
                guard let typed = Double(text), PictureLayout.customSideRange.contains(typed) else { return }
                if Double(value) != typed.rounded() { value = typed.rounded() }
            }
            // Such as when width and height change places.
            .onChange(of: value, initial: true) { if Double(text) != Double(value) { showValue() } }
            .onChange(of: isFocused) { if !isFocused { showValue() } }
            .onSubmit(showValue)
    }

    private func showValue() { text = String(Int(value)) }
}

#Preview {
    ExportSheet(
        model: ExportModel(scene: ExportScene(
            content: .graph(functions: [], viewport: GraphViewport()), size: CGSize(width: 800, height: 600),
            isGridShown: true
        )),
        onEnd: { _ in }
    )
}
