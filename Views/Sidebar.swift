import SwiftUI

struct Sidebar: View {
    @ObservedObject var store: PluginStore
    private static let icon: NSImage = {
        guard let file = Bundle.main.url(forResource: "PluginCheck", withExtension: "icns"),
            let picture = NSImage(contentsOf: file)
        else { return NSApp.applicationIconImage }
        return picture
    }()
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: Self.icon).resizable().frame(width: 36, height: 36)
                Text("Plugin Check").font(.system(size: 17, weight: .bold)).tracking(-0.48)
            }.padding(.leading, 4).padding(.top, 20).padding(.bottom, 18)
            account
            VStack(spacing: 3) {
                item(.overview)
                item(.changes)
                item(.history)
            }
            group("CATALOG", [.all, .installed, .available, .other, .local])
            group("ACCOUNTS", [.compare, .picks, .sets])
            Spacer(minLength: 10)
            if !store.example {
                Button {
                    store.showWatch = true
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: store.watching ? "waveform.path.ecg" : "bell.slash").font(
                            .system(size: 15, weight: .medium)
                        )
                        .foregroundStyle(store.watching ? Color.sea : Color.ochre)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.watching ? "Auto checks on" : "Checks paused").font(
                                .system(size: 12, weight: .semibold)
                            ).lineLimit(1)
                            Text(store.watching ? store.notificationStatus : "Resume monitoring").font(.caption)
                                .foregroundStyle(Color.subdued).lineLimit(2)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Color.subdued)
                    }.contentShape(Rectangle()).padding(11).panel(12)
                }.buttonStyle(.plain)
            }
            Button {
                store.showHelp = true
            } label: {
                Label("How it works", systemImage: "questionmark.circle")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.subdued)
            }.buttonStyle(.plain).padding(.top, 13).padding(.leading, 10)
        }.padding(.horizontal, 13).padding(.bottom, 18).background(Color.rail)
    }
    var account: some View {
        let alias = store.report?.active.alias ?? "Connecting"
        return HStack(spacing: 9) {
            ZStack {
                Circle().fill(
                    LinearGradient(
                        colors: [.violet, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text(
                    store.example
                        ? "D"
                        : String(alias.split(separator: " ").last.flatMap { Int($0) }.map { String($0) } ?? "•")
                )
                .foregroundStyle(.white).font(.system(size: 13, weight: .bold, design: .rounded))
            }.frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(alias).font(.system(size: 12.5, weight: .semibold))
                Text(
                    store.example
                        ? "Demo workspace"
                        : store.revealIdentity ? (store.report?.email ?? "Checking") : "Email hidden"
                )
                .font(.system(size: 11)).foregroundStyle(Color.subdued).lineLimit(1).truncationMode(.middle)
                .help(store.revealIdentity ? (store.report?.email ?? "") : "Your email is hidden")
            }
            Spacer(minLength: 0)
            if !store.example {
                Button {
                    store.revealIdentity.toggle()
                } label: {
                    Image(systemName: store.revealIdentity ? "eye.slash" : "eye").font(.system(size: 12))
                        .foregroundStyle(Color.subdued)
                }.buttonStyle(.plain).help(store.revealIdentity ? "Hide email" : "Show signed-in email")
                    .accessibilityLabel(store.revealIdentity ? "Hide email" : "Show signed-in email")
            }
        }.padding(.horizontal, 9).padding(.bottom, 18)
    }
    func group(_ title: String, _ items: [SectionID]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).smallLabel().padding(.top, 16).padding(.leading, 10).padding(.bottom, 4)
            ForEach(items) { s in item(s) }
        }
    }
    func item(_ s: SectionID) -> some View {
        let active = store.section == s && store.query.isEmpty
        let count = s == .sets ? store.setups.count : store.rows(s).count
        return Button {
            store.choose(s)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: s.icon).font(.system(size: 14, weight: .medium)).frame(width: 18)
                    .foregroundStyle(active ? Color.iris : Color.subdued)
                Text(s.rawValue).font(.system(size: 13, weight: active ? .semibold : .regular)).foregroundStyle(
                    active ? Color.iris : Color.ink)
                Spacer()
                if ![.compare, .overview, .history].contains(s), store.report != nil {
                    Text(String(count)).font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(
                            s == .changes && count > 0 ? Color.ochre : active ? Color.iris : Color.subdued)
                }
            }.padding(.horizontal, 10).frame(height: 32)
                .background(active ? Color.iris.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 9))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }
}
