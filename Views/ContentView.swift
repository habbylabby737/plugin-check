import SwiftUI

struct ContentView: View {
    @ObservedObject var store: PluginStore
    @FocusState private var focus: Bool
    var searching: Bool { !store.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var body: some View {
        HStack(spacing: 0) {
            Sidebar(store: store).frame(width: 218)
            Rectangle().fill(Color.edge).frame(width: 1)
            VStack(spacing: 0) {
                header
                if store.busy || !store.notice.isEmpty { banner }
                main
                if !store.selected.isEmpty { reviewBar }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.frame(minWidth: 974, minHeight: 668)
            .background(Color.canvas).foregroundStyle(Color.ink).tint(.iris)
            .onChange(of: store.focusSearch) { _, _ in focus = true }
            .sheet(isPresented: $store.showWatch) { WatchSettings(store: store) }
            .sheet(isPresented: $store.showHelp) { HelpView() }
            .sheet(isPresented: $store.showConfirm) { ConfirmView(store: store) }
            .sheet(isPresented: $store.namingSetup) { SaveSetupView(store: store) }
            .sheet(item: $store.inspecting) { row in ListingInfo(row: row) }
            .sheet(isPresented: $store.showDemo) { DemoSheet() }
    }
    @ViewBuilder var main: some View {
        if store.report == nil {
            VStack(spacing: 14) {
                Spacer()
                if store.failed {
                    SymbolTile(icon: "person.crop.circle.badge.exclamationmark", tone: .ochre, size: 55)
                    Text("Connect Codex to get started").font(.title2.bold())
                    Text("Sign in to the ChatGPT desktop app or Codex on this Mac.").foregroundStyle(
                        Color.subdued)
                    HStack {
                        Button("Explore demo") { store.showDemo = true }.buttonStyle(ActionStyle())
                        Button("Try again") { store.scan("start") }.buttonStyle(ActionStyle(solid: true))
                    }
                } else {
                    ProgressView().controlSize(.large)
                    Text("Reading your plugins").font(.title2.weight(.medium))
                    Text("You can explore a sample while the catalog loads.").foregroundStyle(Color.subdued)
                    Button("Explore demo") { store.showDemo = true }.buttonStyle(ActionStyle())
                }
                Spacer()
            }.frame(maxWidth: .infinity)
        } else if searching {
            CatalogView(store: store)
        } else {
            switch store.section {
            case .overview: Overview(store: store)
            case .history: HistoryView(store: store)
            case .sets: SetupsView(store: store)
            default: CatalogView(store: store)
            }
        }
    }
    var header: some View {
        HStack(spacing: 9) {
            Text(searching ? "Search" : store.section.rawValue)
                .font(.system(size: 23, weight: .bold)).tracking(-0.7).lineLimit(1)
            Spacer(minLength: 6)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.subdued)
                TextField("Search all plugins", text: $store.query).textFieldStyle(.plain).focused($focus)
                    .onExitCommand {
                        store.query = ""
                        focus = false
                    }
                if store.query.isEmpty {
                    Text("⌘F").font(.system(size: 11, weight: .medium)).foregroundStyle(Color.subdued)
                } else {
                    Button {
                        store.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.subdued)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }.padding(.horizontal, 11).frame(width: 202, height: 33).panel(9)
            if store.example {
                Label("Sample data", systemImage: "scope").font(.caption.bold()).foregroundStyle(Color.iris)
                    .padding(.horizontal, 6)
            } else {
                Button {
                    store.scan("quick")
                } label: {
                    Label("Check now", systemImage: "arrow.clockwise")
                }
                .buttonStyle(ActionStyle()).keyboardShortcut("r").disabled(store.busy)
                .help("Recheck installations for the active account")
                Button {
                    store.scan("full")
                } label: {
                    Label("Find new", systemImage: "sparkle.magnifyingglass")
                }
                .buttonStyle(ActionStyle(solid: true)).keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(store.busy)
                .help("Refresh the signed-in catalog, including new plugins and versions")
            }
            Menu {
                Button("Save current setup…") { store.namingSetup = true }.disabled(
                    !store.usable || store.rows(.installed).isEmpty)
                Button("Import setup…") { store.importSetup() }.disabled(store.demo)
                Button("Export inventory as CSV…") { store.exportCatalog() }.disabled(
                    store.demo || !store.usable)
                Divider()
                Button("Find a plugin") { store.focusSearch = UUID() }
                if !store.example {
                    Button("Explore demo") { store.showDemo = true }
                    Button("Automatic checks…") { store.showWatch = true }
                }
                Button("How it works") { store.showHelp = true }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().frame(width: 24)
            .accessibilityLabel("More actions")
        }.padding(.horizontal, 25).padding(.top, 21).padding(.bottom, 19)
    }
    var banner: some View {
        HStack(spacing: 10) {
            if store.busy {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: store.failed ? "exclamationmark.triangle" : "info.circle")
            }
            Text(store.busy ? store.operation : store.notice).font(.callout).fixedSize(
                horizontal: false, vertical: true
            ).lineLimit(4)
            Spacer()
            if !store.busy {
                Button {
                    store.notice = ""
                } label: {
                    Image(systemName: "xmark")
                }.buttonStyle(.plain).accessibilityLabel("Dismiss")
            }
        }.padding(11).background(
            (store.failed ? Color.ochre : Color.iris).opacity(0.10), in: RoundedRectangle(cornerRadius: 10)
        )
        .padding(.horizontal, 25).padding(.bottom, 12)
    }
    var reviewBar: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.iris)
            Text("\(store.selectedRows.count) selected").fontWeight(.semibold)
            Button("Clear") { store.selected.removeAll() }.buttonStyle(.link)
            Spacer()
            Button(store.demo ? "Preview selection" : "Review & install…") { store.showConfirm = true }
                .buttonStyle(ActionStyle(solid: true)).disabled(!store.usable)
        }.padding(.horizontal, 25).padding(.vertical, 13).background(Color.surface)
    }
}
