//
//  SettingsView.swift
//  PlumaPlot
//

import SwiftUI

/// The Settings window. Opens with the pane that was used last.
struct SettingsView: View {
    nonisolated enum Pane: String, CaseIterable, Sendable {
        case general, graphs, fractals, export, shortcuts

        var title: String {
            switch self {
            case .general: "General"
            case .graphs: "Graphs"
            case .fractals: "Fractals"
            case .export: "Export"
            case .shortcuts: "Shortcuts"
            }
        }

        var systemImage: String {
            switch self {
            case .general: "gearshape"
            case .graphs: AppMode.graph.systemImage
            case .fractals: AppMode.fractal.systemImage
            case .export: "square.and.arrow.up"
            case .shortcuts: "keyboard"
            }
        }

        static let setting = AppSetting(key: "SettingsPane", defaultValue: Self.general)
    }

    @AppStorage(Pane.setting) private var pane

    var body: some View {
        TabView(selection: $pane) {
            ForEach(Pane.allCases, id: \.self) { pane in
                Tab(pane.title, systemImage: pane.systemImage, value: pane) { SettingsPane(pane: pane) }
            }
        }
        .frame(width: 540)
    }
}

/// One of them, as high as what is in it.
struct SettingsPane: View {
    let pane: SettingsView.Pane

    var body: some View {
        switch pane {
        case .general: form { GeneralSettings() }
        case .graphs: form { GraphSettings() }
        case .fractals: form { FractalSettings() }
        case .export: form { ExportSettings() }
        case .shortcuts: ShortcutSettings().frame(height: 540)
        }
    }

    private func form(@ViewBuilder content: () -> some View) -> some View {
        Form(content: content)
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Panes

private struct GeneralSettings: View {
    @AppStorage(AppSettings.startMode) private var startMode
    @AppStorage(AppSettings.showsSidebar) private var showsSidebar
    @AppStorage(AppSettings.usesNaturalInput) private var usesNaturalInput
    @AppStorage(AppSettings.zoomSpeed) private var zoomSpeed

    /// Twice and half as fast are as far from the middle.
    private var zoomSteps: Binding<Double> {
        Binding { log2(zoomSpeed.clamped(to: AppSettings.zoomSpeedRange)) } set: {
            zoomSpeed = exp2(($0 * 2).rounded() / 2)
        }
    }

    var body: some View {
        Section("New Windows") {
            Picker("Start with", selection: $startMode) {
                ForEach(AppMode.allCases, id: \.self) { Text($0.title) }
            }
            Toggle("Show the sidebar", isOn: $showsSidebar)
        }
        Section {
            Toggle(isOn: $usesNaturalInput) {
                Text("Natural input")
                Text("Type math the way it looks, rather than as text")
            }
        }
        Section {
            Slider(
                value: zoomSteps,
                in: log2(AppSettings.zoomSpeedRange.lowerBound)...log2(AppSettings.zoomSpeedRange.upperBound)
            ) {
                Text("Zoom speed")
            } minimumValueLabel: {
                Text("Slow")
            } maximumValueLabel: {
                Text("Fast")
            }
            .accessibilityValue("\(zoomSpeed.formatted(.number.precision(.fractionLength(0...2)))) times")
        } footer: {
            Text("When scrolling with a mouse or trackpad.").formNote()
        }
    }
}

private struct GraphSettings: View {
    @AppStorage(AppSettings.showsGraphGrid) private var showsGrid
    @AppStorage(AppSettings.lineThickness) private var thickness
    @AppStorage(AppSettings.showsSpaceGrid) private var showsSpaceGrid
    @AppStorage(AppSettings.showsSurfaceGrid) private var showsSurfaceGrid
    @AppStorage(AppSettings.isOrthographic) private var isOrthographic
    @AppStorage(AppSettings.hasWalls) private var hasWalls

    var body: some View {
        Section("New Functions") {
            LabeledContent("Line thickness") {
                HStack(spacing: 8) {
                    ThicknessSlider(title: "Line thickness", thickness: $thickness)
                    Text("\(thickness, format: .number) pt")
                        .monospacedDigit()
                        .foregroundStyle(.note)
                        .frame(width: 44, alignment: .trailing)
                }
            }
        }
        Section("New Graphs") { Toggle("Show the grid", isOn: $showsGrid) }
        Section {
            Toggle("Show the grid", isOn: $showsSpaceGrid)
            Toggle(isOn: $showsSurfaceGrid) {
                Text("Surface grid")
                Text("Lines at round numbers on surfaces")
            }
            Toggle(isOn: $hasWalls) {
                Text("Walls at jumps")
                Text("Join the steps of functions such as floor(x)")
            }
            Toggle(isOn: $isOrthographic) {
                Text("Orthographic")
                Text("Parallel lines stay parallel, without perspective")
            }
        } header: {
            Text("New 3D Graphs")
        } footer: {
            Text("Open windows and saved files stay as they are.").formNote()
        }
    }
}

private struct FractalSettings: View {
    @AppStorage(AppSettings.paletteID) private var paletteID
    @AppStorage(AppSettings.detail) private var detail
    @AppStorage(AppSettings.showsFractalGrid) private var showsGrid
    @AppStorage(AppSettings.showsSmallPicture) private var showsSmallPicture
    private let library = PaletteLibrary.shared

    var body: some View {
        Section {
            Picker("Colors", selection: Binding {
                // One's own can be deleted by now.
                library.all.contains { $0.id == paletteID } ? paletteID : AppSettings.paletteID.defaultValue
            } set: { paletteID = $0 }) {
                ForEach(FractalPalette.all) { Text($0.name) }
                if !library.custom.isEmpty {
                    Divider()
                    ForEach(library.custom) { Text($0.name) }
                }
            }
            Slider(value: $detail, in: FractalExplorer.detailRange) {
                Text("Detail")
            } minimumValueLabel: {
                Text("Faster")
            } maximumValueLabel: {
                Text("Finer")
            }
            Toggle("Show the grid", isOn: $showsGrid)
            Toggle(isOn: $showsSmallPicture) {
                Text("Show the small picture")
                Text("The Julia set of the point, or the set it is from")
            }
        } header: {
            Text("New Fractals")
        } footer: {
            Text("Open windows and saved files stay as they are.").formNote()
        }
    }
}

private struct ExportSettings: View {
    @AppStorage(AppSettings.exportFormat) private var format
    @AppStorage(AppSettings.exportSize) private var size
    @AppStorage(AppSettings.exportAppearance) private var appearance

    var body: some View {
        Section {
            Picker("Format", selection: $format) {
                // Only 3D graphs can be models.
                ForEach(ExportFormat.allCases.filter { $0 != .stl }, id: \.self) { Text($0.title) }
            }
            Picker("Size", selection: $size) {
                ForEach(ExportSize.allCases, id: \.self) { Text($0.title) }
            }
            Picker("Appearance", selection: $appearance) {
                ForEach(AppSettings.ExportAppearance.allCases, id: \.self) { Text($0.title) }
            }
        } header: {
            Text("Start With")
        } footer: {
            Text(
                "You can still change these for each export. Fractals can’t be PDF documents and graphs can’t "
                    + "be JPEG images, so they start with PNG instead."
            )
            .formNote()
        }
    }
}

#Preview {
    SettingsView()
}
