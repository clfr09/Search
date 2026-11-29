import AppKit
import SwiftUI

/// A colour you gave a tab from its menu (Colour), to tell apart two tabs
/// that wear the same icon: two pinned Outlooks for two accounts. Kept on
/// the tab, in pins.json for a pin (PinDef.colour) and in the session for
/// any other tab (Session.Entry.colour); nil, the tab has none and neither
/// file says anything.
enum TabColour: String, Codable, CaseIterable, Identifiable {
    case red, orange, yellow, green, blue, purple

    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var color: Color { Color(nsColor: nsColor) }

    var nsColor: NSColor {
        switch self {
        case .red: return .systemRed
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .green: return .systemGreen
        case .blue: return .systemBlue
        case .purple: return .systemPurple
        }
    }

    /// A filled circle for its line in the menu. Not a template, so the menu
    /// draws it in its colour rather than in the menu's ink.
    var menuImage: NSImage {
        let image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            self.nsColor.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}

/// A coloured dot on a tab's icon: the colour given to the tab (TabColour),
/// else one taken from a coloured-circle emoji at the start of its name
/// ("🔵 Outlook UniBe"). Two tabs of the same site wear the same icon; the
/// dot tells them apart without hovering. On the bottom trailing corner of
/// a pin; on the leading one of a tab, whose trailing corner is AgentMark's.
struct PinColourDot: View {
    @ObservedObject var tab: Tab
    var leading = false

    static func colour(for name: String?) -> Color? {
        guard let first = name?.trimmingCharacters(in: .whitespaces).first else { return nil }
        switch first {
        case "🔴": return .red
        case "🟠": return .orange
        case "🟡": return .yellow
        case "🟢": return .green
        case "🔵": return .blue
        case "🟣": return .purple
        case "🟤": return .brown
        case "⚫": return .black
        case "⚪": return .white
        default: return nil
        }
    }

    var body: some View {
        if let colour = tab.colour?.color ?? PinColourDot.colour(for: tab.name) {
            Circle()
                .fill(colour)
                .frame(width: 7, height: 7)
                .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
                .offset(x: leading ? -2.5 : 2.5, y: 2.5)
                .allowsHitTesting(false)
        }
    }
}

/// The tab menu's Colour: one line for each colour with its dot, a check
/// on the tab's own, and None. Kept as rename keeps a name (see
/// Browser.setColour).
struct TabColourMenu: View {
    @ObservedObject var browser: Browser
    @ObservedObject var tab: Tab

    var body: some View {
        Menu("Colour") {
            ForEach(TabColour.allCases) { colour in
                Toggle(isOn: Binding(get: { tab.colour == colour },
                                     set: { _ in browser.setColour(tab.colour == colour ? nil : colour, of: tab) })) {
                    Label {
                        Text(colour.title)
                    } icon: {
                        Image(nsImage: colour.menuImage)
                    }
                }
            }
            Divider()
            Toggle("None", isOn: Binding(get: { tab.colour == nil },
                                         set: { _ in browser.setColour(nil, of: tab) }))
        }
    }
}
