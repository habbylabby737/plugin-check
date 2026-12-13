import AppKit
import SwiftUI

extension Color {
    static func pc(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
                return NSColor(
                    srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: 1)
            })
    }
    static let canvas = pc(0xF6F7FB, 0x12141B)
    static let surface = pc(0xFFFFFF, 0x1D202B)
    static let rail = pc(0xECEFF6, 0x171923)
    static let edge = pc(0xDDE2ED, 0x303444)
    static let ink = pc(0x172034, 0xF2F3FA)
    static let subdued = pc(0x56627A, 0xAEB6CA)
    static let iris = pc(0x5549C9, 0xAFA5FF)
    static let sea = pc(0x096D60, 0x56DCB2)
    static let ochre = pc(0x9F4A13, 0xFFB676)
    static let coral = pc(0xAD3457, 0xFF91AF)
    static let violet = Color(red: 0.34, green: 0.28, blue: 0.80)
    static let mintGlow = Color(red: 0.36, green: 0.93, blue: 0.78)
    static let lilac = Color(red: 0.64, green: 0.60, blue: 1)
    static let goldGlow = Color(red: 1, green: 0.76, blue: 0.51)
}
struct SoftPanel: ViewModifier {
    var radius: CGFloat
    func body(content: Content) -> some View {
        content.background(Color.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(
                    Color.edge, lineWidth: 0.8))
    }
}
extension View {
    func panel(_ radius: CGFloat = 16) -> some View { modifier(SoftPanel(radius: radius)) }
    func smallLabel() -> some View {
        font(.system(size: 10, weight: .semibold)).tracking(0.85).foregroundStyle(Color.subdued)
    }
}
struct ActionStyle: ButtonStyle {
    @Environment(\.isEnabled) var enabled
    var solid = false
    var slim = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: slim ? 11.5 : 12.5, weight: .semibold))
            .foregroundStyle(solid ? Color.white : Color.ink)
            .padding(.horizontal, slim ? 10 : 13).frame(height: slim ? 27 : 33)
            .background(solid ? Color.violet : Color.surface, in: RoundedRectangle(cornerRadius: 9))
            .overlay(
                RoundedRectangle(cornerRadius: 9).strokeBorder(
                    solid ? Color.white.opacity(0.10) : Color.edge, lineWidth: 1)
            )
            .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.48)
            .contentShape(RoundedRectangle(cornerRadius: 9))
    }
}
struct SymbolTile: View {
    let icon: String
    var tone: Color = .iris
    var size: CGFloat = 35
    var body: some View {
        Image(systemName: icon).font(.system(size: size * 0.45, weight: .medium))
            .symbolRenderingMode(.hierarchical).foregroundStyle(tone)
            .frame(width: size, height: size)
            .background(tone.opacity(0.11), in: RoundedRectangle(cornerRadius: size * 0.30))
            .accessibilityHidden(true)
    }
}
struct PluginIcon: View {
    let row: Listing
    var size: CGFloat = 36
    var kind: (String, Color) {
        let slug = row.slug.lowercased()
        if !row.directory { return ("desktopcomputer", .iris) }
        let categories: [([String], String, Color)] = [
            (["video", "capture", "replay", "movie"], "play.rectangle.fill", .coral),
            (["web", "sites", "browser"], "globe", .iris),
            (["design", "svg", "creative", "visual"], "paintpalette.fill", .coral),
            (["mail", "contacts"], "envelope.fill", .iris),
            (["calendar", "meeting"], "calendar", .ochre),
            (["game"], "gamecontroller.fill", .iris),
            (["data", "sales", "financ", "analytics", "accounting"], "chart.bar.fill", .sea),
            (["science", "lab", "health", "biology"], "atom", .sea),
            (["github", "build", "dev", "code", "mobile"], "chevron.left.forwardslash.chevron.right", .iris),
            (["file", "drive", "box", "storage"], "folder.fill", .ochre),
            (["write", "page", "text", "notes"], "doc.text.fill", .iris),
        ]
        for group in categories where group.0.contains(where: { slug.contains($0) }) {
            return (group.1, group.2)
        }
        if row.batch { return ("sparkles", .iris) }
        if (row.detail?.apps ?? 0) > 0 { return ("square.grid.2x2.fill", .sea) }
        return ("puzzlepiece.extension.fill", .iris)
    }
    var body: some View {
        let value = kind
        SymbolTile(icon: value.0, tone: value.1, size: size)
    }
}
struct StatePill: View {
    var row: Listing?
    var concise: Bool = false
    var text: String {
        guard let row else { return "Not listed" }
        if row.included { return concise ? "Default" : "Installed by default" }
        return row.state
    }
    var tone: Color {
        if row?.active == true { return .sea }
        if row?.state == "Available" { return .iris }
        if row?.state == "Not listed" || row == nil { return .subdued }
        return .ochre
    }
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(tone).frame(width: 5, height: 5)
            Text(text).font(.system(size: 11, weight: .semibold)).lineLimit(2)
        }.padding(.horizontal, 9).padding(.vertical, 5)
            .foregroundStyle(tone).background(tone.opacity(0.09), in: Capsule())
            .accessibilityElement(children: .combine)
    }
}
struct EmptyMessage: View {
    let icon: String
    let title: String
    let note: String
    var body: some View {
        VStack(spacing: 12) {
            SymbolTile(icon: icon, size: 52)
            Text(title).font(.system(size: 18, weight: .semibold))
            Text(note).font(.system(size: 13)).lineSpacing(3).foregroundStyle(Color.subdued)
                .multilineTextAlignment(.center).frame(maxWidth: 390).fixedSize(
                    horizontal: false, vertical: true)
        }.padding(25).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
