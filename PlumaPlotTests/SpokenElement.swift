import AppKit
import Testing

/// Something that VoiceOver finds. SwiftUI's elements have the methods of NSAccessibilityProtocol, but don't
/// conform to it.
struct SpokenElement {
    let object: NSObject

    subscript(attribute: String) -> Any? {
        object.responds(to: Selector((attribute))) ? object.value(forKey: attribute) : nil
    }

    var role: String { self["accessibilityRole"] as? String ?? "" }
    var label: String { self["accessibilityLabel"] as? String ?? "" }
    /// On screen, where y goes up.
    var frame: CGRect? { (self["accessibilityFrame"] as? NSValue)?.rectValue }
    /// For switches and the like.
    var isOn: Bool? { (self["accessibilityValue"] as? NSNumber)?.boolValue }
    var actions: [NSAccessibilityCustomAction] {
        self["accessibilityCustomActions"] as? [NSAccessibilityCustomAction] ?? []
    }

    /// What it is called, with a label or a title.
    var name: String? { text("accessibilityLabel") ?? text("accessibilityTitle") }

    /// `nil` if it is empty.
    func text(_ attribute: String) -> String? {
        (self[attribute] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Itself and everything in it, but not scroll bars, whose parts have no names in any app.
    var all: [SpokenElement] {
        if role == "AXScrollBar" { return [] }
        let children = self["accessibilityChildren"] as? [Any] ?? []
        return [self] + children.compactMap { $0 as? NSObject }.flatMap { SpokenElement(object: $0).all }
    }

    func press() { object.perform(#selector(NSAccessibilityProtocol.accessibilityPerformPress)) }

    func perform(_ actionName: String) throws {
        let action = try #require(actions.first { $0.name == actionName }, "\(actionName)")
        if let handler = action.handler {
            _ = handler()
        } else {
            _ = action.target?.perform(action.selector, with: action)
        }
    }
}

extension NSWindow {
    var spokenElements: [SpokenElement] { contentView.map { SpokenElement(object: $0).all } ?? [] }
}

/// SwiftUI only describes itself once something asks for it, as VoiceOver does.
func withVoiceOver(_ body: () async throws -> Void) async throws {
    let attribute = NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")
    NSApp.accessibilitySetValue(true, forAttribute: attribute)
    defer { NSApp.accessibilitySetValue(false, forAttribute: attribute) }
    try await body()
}

struct VoiceOver: TestTrait, TestScoping {
    func provideScope(
        for test: Test, testCase: Test.Case?,
        performing function: @concurrent @Sendable () async throws -> Void
    ) async throws {
        try await withVoiceOver(function)
    }
}

extension Trait where Self == VoiceOver {
    static var voiceOver: Self { Self() }
}
