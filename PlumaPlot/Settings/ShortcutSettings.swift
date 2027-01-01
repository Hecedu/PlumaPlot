//
//  ShortcutSettings.swift
//  PlumaPlot
//

import AppKit
import SwiftUI

/// All commands and their keyboard shortcuts, to change them.
struct ShortcutSettings: View {
    @State var editor = ShortcutEditor()
    @State private var searchText = ""
    @State private var asksToRestore = false

    /// By name, by menu or by shortcut.
    static func commands(in menu: AppCommand.Menu, matching text: String, store: ShortcutStore) -> [AppCommand] {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !menu.title.localizedStandardContains(text) else { return menu.commands }
        return menu.commands.filter { command in
            command.title.localizedStandardContains(text) || store.shortcuts(for: command).contains {
                $0.symbols.localizedStandardContains(text) || $0.spokenText.localizedStandardContains(text)
            }
        }
    }

    var body: some View {
        let sections = AppCommand.Menu.allCases.map { menu in
            (menu: menu, commands: Self.commands(in: menu, matching: searchText, store: editor.store))
        }.filter { !$0.commands.isEmpty }

        VStack(spacing: 0) {
            TextField("Search", text: $searchText, prompt: Text("Search commands or shortcuts"))
                .borderedField(label: "Search commands or shortcuts")
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 4)

            Form {
                ForEach(sections, id: \.menu) { section in
                    Section(section.menu.title) {
                        ForEach(section.commands) { ShortcutRow(command: $0, editor: editor) }
                    }
                }
            }
            .formStyle(.grouped)
            .overlay {
                if sections.isEmpty { ContentUnavailableView.search(text: searchText) }
            }

            Divider()
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Click a shortcut and press the new keys. A letter alone works while you aren’t typing.")
                    .font(.callout)
                    .foregroundStyle(.note)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Restore Defaults…") { asksToRestore = true }
                    .disabled(!editor.store.hasChanges)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .confirmationDialog("Restore all keyboard shortcuts?", isPresented: $asksToRestore) {
            Button("Restore Defaults", action: editor.restoreAll)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The shortcuts that you changed go back to the original ones.")
        }
        // Another pane or window takes over.
        .onDisappear(perform: editor.cancel)
    }
}

private struct ShortcutRow: View {
    let command: AppCommand
    let editor: ShortcutEditor

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(command.title).accessibilityHidden(true)
                Spacer(minLength: 8)
                if editor.store.isChanged(command) {
                    button("Restore", systemImage: "arrow.uturn.backward", help: restoreHelp) {
                        editor.restore(command)
                    }
                }
                if editor.store.shortcut(for: command) != nil {
                    button("Remove", systemImage: "xmark", help: "Remove this shortcut") {
                        editor.remove(command)
                    }
                }
                ShortcutField(command: command, editor: editor)
            }
            if let attempt = editor.attempt, attempt.command == command { message(for: attempt) }
        }
    }

    private var restoreHelp: String {
        command.standardShortcut.map { "Go back to \($0.symbols)" } ?? "Go back to no shortcut"
    }

    private func button(
        _ title: String, systemImage: String, help: String, action: @escaping () -> Void
    ) -> some View {
        IconButton(
            title: "\(title) shortcut for \(command.title)", systemImage: systemImage, help: help,
            width: 24, height: 24, action: action
        )
        .font(.callout)
    }

    private func message(for attempt: ShortcutEditor.Attempt) -> some View {
        HStack(alignment: .firstTextBaseline) {
            let text = attempt.problem.message(for: attempt.shortcut)
            Label(text, systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(.note)
                .fixedSize(horizontal: false, vertical: true)
                .onAppear { AccessibilityNotification.Announcement(text).post() }
            Spacer(minLength: 8)
            if case .usedByCommand = attempt.problem {
                Button("Use Here Instead", action: editor.useAnyway)
                    .help("Take it from the other command")
            }
        }
    }
}

/// Shows the shortcut, and takes a new one after a click.
private struct ShortcutField: View {
    let command: AppCommand
    let editor: ShortcutEditor
    @AccessibilityFocusState private var isFocused: Bool

    var body: some View {
        let isRecording = editor.recorded == command
        let shortcut = editor.store.shortcut(for: command)
        Button { isRecording ? editor.cancel() : editor.record(command) } label: {
            Text(isRecording ? "Press keys…" : shortcut?.symbols ?? "None")
                .foregroundStyle(isRecording || shortcut == nil ? AnyShapeStyle(.note) : AnyShapeStyle(.primary))
                .lineLimit(1)
                .frame(width: 110, height: 24)
                .background(.primary.opacity(0.06), in: .rect(cornerRadius: 6))
                .overlay {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(
                        isRecording ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.15)),
                        lineWidth: isRecording ? 2 : 1
                    )
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background {
            if isRecording { KeyCatcher(onPress: editor.press, onEnd: editor.cancel) }
        }
        .help(isRecording ? "Press the new shortcut, Delete for none, or Esc to cancel" : "Change this shortcut")
        .accessibilityLabel("Shortcut for \(command.title)")
        .accessibilityValue(isRecording ? "Waiting for keys" : shortcut?.spokenText ?? "None")
        .accessibilityHint("Press the new shortcut, Delete for none, or Escape to cancel")
        .accessibilityFocused($isFocused)
        .onChange(of: isRecording) { if !isRecording { isFocused = true } }
    }
}

/// Has the keyboard focus, and gets all keys before the menu bar does.
struct KeyCatcher: NSViewRepresentable {
    let onPress: (KeyShortcut) -> Void
    /// Called when something else takes the focus.
    let onEnd: () -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.onPress = onPress
        view.onEnd = onEnd
    }

    static func dismantleNSView(_ view: CatcherView, coordinator: ()) { view.onEnd = {} }

    final class CatcherView: NSView {
        var onPress: (KeyShortcut) -> Void = { _ in }
        var onEnd: () -> Void = {}

        override var acceptsFirstResponder: Bool { true }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
        }

        override func resignFirstResponder() -> Bool {
            // Not while views are updated.
            Task { onEnd() }
            return super.resignFirstResponder()
        }

        /// Keys with Command come here first.
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard event.type == .keyDown, window?.firstResponder === self else { return false }
            take(event)
            return true
        }

        override func keyDown(with event: NSEvent) { take(event) }

        private func take(_ event: NSEvent) {
            guard !event.isARepeat else { return }
            if let shortcut = KeyShortcut(event) { onPress(shortcut) } else { NSSound.beep() }
        }
    }
}

#Preview {
    ShortcutSettings().frame(width: 540, height: 540)
}
