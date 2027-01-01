//
//  WindowTabs.swift
//  PlumaPlot
//

import AppKit
import Observation

/// The windows that share a frame as tabs. The system still groups them, for its commands in the menus, but
/// its bar goes across the sidebar and pushes it down. `WindowTabBar` takes its place.
@Observable final class WindowTabs {
    struct Tab: Identifiable, Equatable {
        let id: ObjectIdentifier
        let title: String
    }

    /// Also with a single tab, if the bar was turned on in the View menu.
    private(set) var isBarShown = false
    private(set) var tabs: [Tab] = []
    private(set) var selectedID: Tab.ID?

    @ObservationIgnored private weak var window: NSWindow?
    @ObservationIgnored private weak var group: NSWindowTabGroup?
    @ObservationIgnored private var windowObservations: [NSKeyValueObservation] = []
    @ObservationIgnored private var groupObservations: [NSKeyValueObservation] = []
    @ObservationIgnored private var titleObservations: [NSKeyValueObservation] = []
    @ObservationIgnored private var updates: (any NSObjectProtocol)?

    isolated deinit { stop() }

    // MARK: Following the window

    func follow(_ window: NSWindow?) {
        guard window !== self.window else { return }
        stop()
        self.window = window
        guard let window else { return }
        windowObservations = [refreshOnChange(of: \.tabGroup, in: window)]
        // Not everything can be observed, such as a new bar of the system. This comes with each event.
        updates = NotificationCenter.default.addObserver(
            forName: NSWindow.didUpdateNotification, object: window, queue: nil
        ) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        refresh()
    }

    private func stop() {
        updates.map(NotificationCenter.default.removeObserver)
        updates = nil
        (windowObservations, groupObservations, titleObservations) = ([], [], [])
        group = nil
    }

    private func refreshOnChange<Object: NSObject, Value>(
        of path: KeyPath<Object, Value>, in object: Object
    ) -> NSKeyValueObservation {
        object.observe(path) { [weak self] _, _ in MainActor.assumeIsolated { self?.refresh() } }
    }

    /// Only changes what is different.
    func refresh() {
        guard let window else { return }
        for accessory in window.titlebarAccessoryViewControllers
        where accessory.layoutAttribute == .bottom && !accessory.isHidden {
            accessory.isHidden = true
        }

        let group = window.tabGroup
        if group !== self.group {
            self.group = group
            groupObservations = group.map {
                [
                    refreshOnChange(of: \.windows, in: $0), refreshOnChange(of: \.selectedWindow, in: $0),
                    refreshOnChange(of: \.isTabBarVisible, in: $0),
                ]
            } ?? []
        }

        let windows = group?.windows ?? []
        let tabs = windows.map { Tab(id: ObjectIdentifier($0), title: $0.tab.title) }
        if tabs != self.tabs {
            if tabs.map(\.id) != self.tabs.map(\.id) {
                titleObservations = windows.map { refreshOnChange(of: \.title, in: $0) }
            }
            self.tabs = tabs
        }
        let selectedID = group?.selectedWindow.map { ObjectIdentifier($0) }
        if selectedID != self.selectedID { self.selectedID = selectedID }
        let isBarShown = group?.isTabBarVisible ?? false
        if isBarShown != self.isBarShown { self.isBarShown = isBarShown }
    }

    // MARK: Actions

    private func window(of id: Tab.ID) -> NSWindow? {
        group?.windows.first { ObjectIdentifier($0) == id }
    }

    func select(_ id: Tab.ID) { window(of: id)?.makeKeyAndOrderFront(nil) }

    /// Asks to keep it first, if needed, with its graph in view.
    func close(_ id: Tab.ID) {
        guard let window = window(of: id) else { return }
        if window.isDocumentEdited { window.makeKeyAndOrderFront(nil) }
        window.performClose(nil)
    }

    func closeOthers(than id: Tab.ID) {
        for tab in tabs where tab.id != id { close(tab.id) }
    }

    func moveToNewWindow(_ id: Tab.ID) { window(of: id)?.moveTabToNewWindow(nil) }

    func showAll() { window?.toggleTabOverview(nil) }

    /// Adds one with an empty graph at the end.
    func add() {
        guard let front = window else { return }
        do {
            let document = try NSDocumentController.shared.openUntitledDocumentAndDisplay(false)
            if document.windowControllers.isEmpty { document.makeWindowControllers() }
            guard let window = document.windowControllers.first?.window else { return }
            if let group {
                if window.tabGroup !== group { group.addWindow(window) }
            } else {
                front.addTabbedWindow(window, ordered: .above)
            }
            window.makeKeyAndOrderFront(nil)
        } catch {
            NSApp.presentError(error)
        }
    }

    func move(_ id: Tab.ID, to index: Int) {
        guard let group, let window = window(of: id), tabs.indices.contains(index),
              tabs[index].id != id else { return }
        // Another one gets selected while it is out of the group.
        let selected = group.selectedWindow
        group.insertWindow(window, at: index)
        if let selected { group.selectedWindow = selected }
        refresh()
    }
}
