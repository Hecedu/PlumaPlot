//
//  AppSettings.swift
//  PlumaPlot
//

import SwiftUI

/// Something to choose in the Settings window, and what it is until then.
nonisolated struct AppSetting<Value: Sendable>: Sendable {
    let key: String
    let defaultValue: Value
}

nonisolated enum AppSettings {
    // MARK: General

    static let startMode = AppSetting(key: "NewWindowMode", defaultValue: AppMode.graph)
    static let showsSidebar = AppSetting(key: "ShowsSidebarInNewWindows", defaultValue: true)
    static let usesNaturalInput = AppSetting(key: "usesNaturalInput", defaultValue: false)
    /// Multiplies how far scrolling zooms.
    static let zoomSpeed = AppSetting(key: "ScrollZoomSpeed", defaultValue: 1.0)
    static let zoomSpeedRange = 0.25...4.0

    // MARK: Graphs

    static let showsGraphGrid = AppSetting(key: "ShowsGridInNewGraphs", defaultValue: true)
    static let lineThickness = AppSetting(key: "NewLineThickness", defaultValue: 2.0)
    static let showsSpaceGrid = AppSetting(key: "ShowsGridInNew3DGraphs", defaultValue: true)
    static let showsSurfaceGrid = AppSetting(key: "ShowsSurfaceGridInNew3DGraphs", defaultValue: false)
    static let isOrthographic = AppSetting(key: "New3DGraphsAreOrthographic", defaultValue: false)
    static let hasWalls = AppSetting(key: "New3DGraphsHaveWalls", defaultValue: false)

    // MARK: Fractals

    static let paletteID = AppSetting(key: "NewFractalPalette", defaultValue: FractalPalette.all[0].id)
    static let detail = AppSetting(key: "NewFractalDetail", defaultValue: 1.0)
    static let showsFractalGrid = AppSetting(key: "ShowsGridInNewFractals", defaultValue: false)
    static let showsSmallPicture = AppSetting(key: "ShowsSmallPictureInNewFractals", defaultValue: true)

    // MARK: Export

    enum ExportAppearance: String, CaseIterable, Sendable {
        case window, light, dark

        var title: String {
            switch self {
            case .window: "Same as Window"
            case .light: "Light"
            case .dark: "Dark"
            }
        }

        func isDark(inDarkWindow isWindowDark: Bool) -> Bool { self == .window ? isWindowDark : self == .dark }
    }

    static let exportFormat = AppSetting(key: "ExportFormat", defaultValue: ExportFormat.png)
    static let exportSize = AppSetting(key: "ExportSize", defaultValue: ExportSize.medium)
    static let exportAppearance = AppSetting(key: "ExportAppearance", defaultValue: ExportAppearance.window)
}

nonisolated extension UserDefaults {
    /// Has the settings. Tests don't have those of whoever runs them, and don't change them.
    static let app: UserDefaults = {
        #if DEBUG
        let name = "PlumaPlotHiddenWindows"
        if HiddenWindows.areWanted, let defaults = UserDefaults(suiteName: name) {
            defaults.removePersistentDomain(forName: name)
            return defaults
        }
        #endif
        return .standard
    }()

    func value<Value>(of setting: AppSetting<Value>) -> Value {
        object(forKey: setting.key) as? Value ?? setting.defaultValue
    }

    func value<Value: RawRepresentable>(of setting: AppSetting<Value>) -> Value {
        (object(forKey: setting.key) as? Value.RawValue).flatMap(Value.init) ?? setting.defaultValue
    }
}

extension AppStorage {
    init(_ setting: AppSetting<Bool>, store: UserDefaults? = nil) where Value == Bool {
        self.init(wrappedValue: setting.defaultValue, setting.key, store: store)
    }

    init(_ setting: AppSetting<Double>) where Value == Double {
        self.init(wrappedValue: setting.defaultValue, setting.key)
    }

    init(_ setting: AppSetting<String>) where Value == String {
        self.init(wrappedValue: setting.defaultValue, setting.key)
    }

    init(_ setting: AppSetting<Value>) where Value: RawRepresentable, Value.RawValue == String {
        self.init(wrappedValue: setting.defaultValue, setting.key)
    }

    init(_ setting: AppSetting<Value>) where Value: RawRepresentable, Value.RawValue == Int {
        self.init(wrappedValue: setting.defaultValue, setting.key)
    }
}

// MARK: - What they are for

nonisolated extension WindowContent {
    /// That of a new window.
    /// - Parameter palettes: All there are. Missing for those of the app.
    static func new(with defaults: UserDefaults = .app, palettes: [FractalPalette]? = nil) -> Self {
        var content = WindowContent()
        content.mode = defaults.value(of: AppSettings.startMode)
        content.isGraphGridShown = defaults.value(of: AppSettings.showsGraphGrid)
        content.isSpaceGridShown = defaults.value(of: AppSettings.showsSpaceGrid)
        content.isSurfaceGridShown = defaults.value(of: AppSettings.showsSurfaceGrid)
        content.spaceViewport.isOrthographic = defaults.value(of: AppSettings.isOrthographic)
        content.spaceViewport.hasWalls = defaults.value(of: AppSettings.hasWalls)
        let thickness = defaults.newLineThickness
        for index in content.graphRows.indices { content.graphRows[index].style.thickness = thickness }
        for index in content.spaceRows.indices { content.spaceRows[index].style.thickness = thickness }

        let paletteID = defaults.value(of: AppSettings.paletteID)
        // It can be one's own, and deleted by now.
        let palettes = palettes ?? FractalPalette.all + PaletteLibrary.saved(in: .app)
        if let palette = palettes.first(where: { $0.id == paletteID }) { content.fractal.palette = palette }
        content.fractal.detail = defaults.value(of: AppSettings.detail).clamped(to: FractalExplorer.detailRange)
        content.fractal.isGridShown = defaults.value(of: AppSettings.showsFractalGrid)
        content.fractal.isThumbnailHidden = !defaults.value(of: AppSettings.showsSmallPicture)
        return content
    }
}

extension UserDefaults {
    /// Of new functions.
    var newLineThickness: Double {
        value(of: AppSettings.lineThickness).clamped(to: PlottedFunction.thicknessRange)
    }
}

extension ExportOptions {
    /// Those to start with in a window.
    static func new(with defaults: UserDefaults = .app) -> Self {
        ExportOptions(
            format: defaults.value(of: AppSettings.exportFormat),
            size: defaults.value(of: AppSettings.exportSize)
        )
    }
}
