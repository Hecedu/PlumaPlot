//
//  SharedViews.swift
//  PlumaPlot
//

import SwiftUI

/// Only a symbol, in an area that is easier to hit.
struct IconButton: View {
    let title: String
    let systemImage: String
    let help: String
    var width = 28.0
    var height = 28.0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(width: width, height: height)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .help(help)
    }
}

/// Reports each frame, with the seconds since the last one.
struct FrameClock: View {
    let onFrame: (Double) -> Void

    var body: some View {
        TimelineView(.animation) { timeline in
            Color.clear.onChange(of: timeline.date) { last, date in
                // Without a jump after the app was busy.
                onFrame(min(date.timeIntervalSince(last), 0.1))
            }
        }
    }
}

private struct SegmentedPicker: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        if #available(macOS 27, *) {
            // The system doesn't dim these by itself.
            content.pickerStyle(.tabs).opacity(isEnabled ? 1 : 0.4)
        } else {
            content.pickerStyle(.segmented)
        }
    }
}

extension View {
    /// For a text field. Hiding its title also hides that from VoiceOver, which reads the label instead.
    func borderedField(label: String) -> some View {
        textFieldStyle(.roundedBorder)
            .labelsHidden()
            .accessibilityLabel(label)
    }

    /// For a picker with its choices next to each other. The chosen one is Liquid Glass, where the system has that.
    func segmentedPicker() -> some View { modifier(SegmentedPicker()) }

    /// Lets VoiceOver say what the elements in it are for.
    func accessibilityGroup(_ label: String) -> some View {
        accessibilityElement(children: .contain).accessibilityLabel(label)
    }
}

extension Text {
    /// Explains something, below a control or a section of a form.
    func formNote(in style: some ShapeStyle = Color.note) -> some View {
        font(.callout)
            .foregroundStyle(style)
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}
