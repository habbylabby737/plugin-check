import SwiftUI

struct CatalogView: View {
    @ObservedObject var store: PluginStore
    var searching: Bool { !store.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var comparing: Bool { store.section == .compare && !searching }
    var filters: [CatalogFilter] {
        if searching { return [] }
        switch store.section {
        case .all: return [.all, .skills, .apps, .included]
        case .available: return [.all, .skills, .apps]
        case .installed: return [.all, .included, .apps]
        case .changes: return [.all, .missing, .new]
        case .picks: return [.all, .missing]
        case .compare: return [.all, .different, .missing]
        default: return []
        }
    }
    var explain: String {
        if searching { return "Results include catalog and desktop plugins. Click a name for details." }
        switch store.section {
        case .available:
            return "Select skills-only plugins to review together. Apps and servers need a separate review."
        case .installed:
            return "Codex reports these plugins installed and enabled. Some apps still need sign-in."
        case .changes:
            return "New listings, changes and missing installs. History keeps confirmed events after review."
        case .other:
            return "Plan restrictions, disabled entries and default plugins without a reported installation."
        case .picks: return "Star the plugins you want across accounts. Missing shows gaps on this account."
        case .local: return "Bundled and runtime components on this Mac, counted separately from your account."
        case .all:
            return "OpenAI entries in your signed-in catalog. Click a name for details and version sources."
        case .compare:
            return "Compare the active account with a saved scan. Missing shows installs the other account has."
        default: return ""
        }
    }
    var body: some View {
        let rows = store.currentRows
        let old = store.otherRows
        let now = Dictionary(uniqueKeysWithValues: store.all.map { ($0.id, $0) })
        let eligible = rows.filter { now[$0.id]?.batch == true }
        VStack(alignment: .leading, spacing: 12) {
            Text(explain).font(.system(size: 12.5)).foregroundStyle(Color.subdued).fixedSize(
                horizontal: false, vertical: true)
            controls(rows, eligible)
            if comparing, let other = store.other, let r = store.report {
                HStack(spacing: 12) {
                    if r.other.count > 1 {
                        Picker(
                            "Compare",
                            selection: Binding(get: { store.other?.key ?? "" }, set: { store.otherID = $0 })
                        ) {
                            ForEach(r.other, id: \.key) { item in Text(item.alias).tag(item.key) }
                        }.frame(width: 171)
                    }
                    Text("Saved " + other.time).foregroundStyle(Color.subdued).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(r.active.alias + (store.example ? " · sample" : " · live")).frame(width: 113)
                    Text(other.alias + " · saved").frame(width: 113)
                    Color.clear.frame(width: 68, height: 1)
                }.font(.caption.weight(.medium)).padding(.horizontal, 16)
            }
            if rows.isEmpty {
                if comparing && store.other == nil {
                    AccountGuide()
                } else {
                    let empty = emptyMessage
                    EmptyMessage(icon: empty.0, title: empty.1, note: empty.2).panel()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { row in
                            PluginRow(
                                store: store, row: row, compare: comparing, current: now[row.id],
                                other: old[row.id])
                            if row.id != rows.last?.id { Divider().padding(.leading, 16) }
                        }
                    }
                }.id(searching ? "search" : store.section.rawValue + store.filter.rawValue).panel()
            }
            Text("Web opens a previously matched page in your browser. Confirm the account before installing.")
                .font(.caption).foregroundStyle(Color.subdued)
        }.padding(.horizontal, 25).padding(.bottom, 18)
    }
    func controls(_ rows: [Listing], _ eligible: [Listing]) -> some View {
        HStack(spacing: 8) {
            if !filters.isEmpty {
                HStack(spacing: 2) {
                    ForEach(filters) { f in
                        let active = store.filter == f
                        Button {
                            store.filter = f
                        } label: {
                            Text(f.rawValue).font(.system(size: 12, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? Color.ink : Color.subdued)
                                .padding(.horizontal, 10).frame(height: 27)
                                .background(
                                    active ? Color.surface : .clear, in: RoundedRectangle(cornerRadius: 7))
                        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
                    }
                }.padding(3).background(Color.edge.opacity(0.66), in: RoundedRectangle(cornerRadius: 10))
            }
            Text("\(rows.count) " + (rows.count == 1 ? "result" : "results")).font(.caption).foregroundStyle(
                Color.subdued)
            Spacer(minLength: 3)
            if !searching && store.section == .picks {
                Button("Star installed") { store.bookmarkInstalled() }.disabled(!store.usable).buttonStyle(
                    ActionStyle(slim: true))
            }
            if !searching && store.section == .changes && !store.rows(.changes).isEmpty {
                Button("Mark reviewed") { store.scan("seen") }.disabled(!store.usable || store.demo)
                    .buttonStyle(ActionStyle(slim: true))
            }
            if !eligible.isEmpty && (!comparing || store.filter == .missing) && (!store.preparing) {
                Button("Select \(eligible.count) eligible") { store.select(eligible) }
                    .buttonStyle(ActionStyle(slim: true)).disabled(!store.usable).help(
                        "Replace the selection with these skills-only entries. Review separately before installing."
                    )
            }
        }
    }
    var emptyMessage: (String, String, String) {
        if searching { return ("magnifyingglass", "No matches", "Try a plugin name, package or catalog ID.") }
        if store.filter == .missing {
            return (
                "checkmark.circle", "No missing installs here", "All matching installs have been accounted for."
            )
        }
        if store.filter != .all {
            return (
                "line.3.horizontal.decrease.circle", "Nothing matches this filter",
                "Choose All to see every entry here."
            )
        }
        switch store.section {
        case .picks:
            return (
                "star", "Choose plugins to keep",
                "Click a star beside a plugin. Your choices stay here when you switch accounts."
            )
        case .changes:
            return (
                "checkmark.circle", "No changes to review",
                "Check now looks for missing installations. Find new refreshes the catalog."
            )
        default: return ("square.grid.2x2", "Nothing here", "Use Find new to check the current catalog.")
        }
    }
}
struct PluginRow: View {
    @ObservedObject var store: PluginStore
    let row: Listing
    let compare: Bool
    let current, other: Listing?
    @State private var hovering = false
    var body: some View {
        let starred = store.picks.contains(row.id)
        HStack(spacing: 12) {
            if row.directory {
                Button {
                    store.star(row)
                } label: {
                    Image(systemName: starred ? "star.fill" : "star").foregroundStyle(
                        starred ? Color.ochre : Color.subdued.opacity(0.78))
                }.buttonStyle(.plain).help("Keep on both · bookmark only").accessibilityLabel(
                    (starred ? "Unstar " : "Star ") + row.name)
            }
            if !compare && row.directory {
                if current?.batch == true {
                    Toggle(
                        "Choose " + row.name,
                        isOn: Binding(get: { store.selected.contains(row.id) }, set: { _ in store.toggle(row) })
                    )
                    .toggleStyle(.checkbox).labelsHidden().frame(width: 16).disabled(!store.usable)
                } else {
                    Color.clear.frame(width: 16, height: 1)
                }
            }
            PluginIcon(row: row, size: 34)
            Button {
                showDetails()
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(row.name).font(.system(size: 13.6, weight: .semibold)).lineLimit(2).fixedSize(
                            horizontal: false, vertical: true)
                        if row.versionNote != nil {
                            Image(systemName: "info.circle").font(.caption).foregroundStyle(Color.iris)
                        }
                        if !compare && !row.notes.isEmpty {
                            Text(row.notes.joined(separator: " · ")).font(.caption.weight(.medium))
                                .foregroundStyle(Color.ochre).lineLimit(2)
                        }
                    }
                    Text(row.info.isEmpty ? row.source : row.info).font(.system(size: 12)).foregroundStyle(
                        Color.subdued
                    ).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help(row.versionNote ?? row.info)
            if compare {
                StatePill(row: current, concise: true).frame(width: 113)
                StatePill(row: other, concise: true).frame(width: 113)
            } else {
                VStack(alignment: .trailing, spacing: 5) {
                    StatePill(row: current)
                    let ver = row.shortVersion
                    Text(row.setup + (ver.isEmpty ? "" : " · " + ver)).font(.caption).foregroundStyle(
                        Color.subdued
                    )
                    .lineLimit(1).minimumScaleFactor(0.90).truncationMode(.middle).help(ver)
                }.frame(width: 153, alignment: .trailing)
            }
            Group {
                if current == nil {
                    Text("Saved").font(.caption).foregroundStyle(Color.subdued)
                } else if row.page != nil && !store.example {
                    Button {
                        store.open(row)
                    } label: {
                        HStack(spacing: 4) {
                            Text("Web")
                            Image(systemName: "arrow.up.right").font(.caption2)
                        }
                    }.buttonStyle(ActionStyle(slim: true)).help(
                        "Page matched " + (row.audit?.date ?? "") + ". Verify your browser account.")
                } else {
                    Button("Details") { showDetails() }.buttonStyle(
                        ActionStyle(slim: true))
                }
            }.frame(width: 68)
        }.padding(.horizontal, 16).padding(.vertical, 13)
            .background(
                store.selected.contains(row.id)
                    ? Color.iris.opacity(0.095) : hovering ? Color.iris.opacity(0.045) : .clear
            )
            .onHover { hovering = $0 }
    }
    func showDetails() {
        if let current {
            store.inspecting = current
        } else {
            store.notice =
                "Only the saved account lists this entry. Switch accounts to check its current details."
        }
    }
}
private struct AccountGuide: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            SymbolTile(icon: "rectangle.split.2x1", tone: .iris, size: 55)
            Text("Compare your accounts").font(.title2.bold())
            step("1", "Switch accounts in the ChatGPT desktop app.")
            step(
                "2", "Keep Plugin Check running. It will read the new account’s catalog when monitoring is on.")
            step(
                "3",
                "Choose Missing to see what the other account has. Use Check now if the account hasn’t changed here."
            )
            Text("Your first scan is kept on this Mac. Plugin Check never switches accounts for you.")
                .font(.callout).foregroundStyle(Color.subdued).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: 430, alignment: .leading).padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
            .panel()
    }
    func step(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number).font(.caption.bold()).foregroundStyle(Color.iris).frame(width: 22, height: 22)
                .background(Color.iris.opacity(0.10), in: Circle())
            Text(text).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }
}
