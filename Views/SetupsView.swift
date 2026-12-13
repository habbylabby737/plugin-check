import SwiftUI

struct SaveSetupView: View {
    @ObservedObject var store: PluginStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var error: String?
    var body: some View {
        let document = SetupDocument(rows: store.all)
        VStack(alignment: .leading, spacing: 18) {
            Label("Save this setup", systemImage: "square.and.arrow.down").font(.title2.bold())
            Text(
                "Remember \(document.plugins.count) enabled account plugins. You can compare this list on another account or export it to a different Mac."
            ).fixedSize(horizontal: false, vertical: true)
            TextField("Setup name", text: $name).textFieldStyle(.roundedBorder)
            Text(
                "Only names and catalog IDs travel with an exported setup. Your connections, account identity and permissions stay here."
            )
            .font(.callout).foregroundStyle(Color.subdued).fixedSize(horizontal: false, vertical: true)
            if let error { Text(error).foregroundStyle(Color.ochre) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save setup") {
                    do {
                        try store.storeSetup(document, title: name)
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }.keyboardShortcut(.defaultAction).disabled(!store.usable || document.plugins.isEmpty)
            }
        }.onAppear {
            name =
                (store.report?.active.alias ?? "Plugins") + " · "
                + Date().formatted(date: .abbreviated, time: .omitted)
        }.padding(26).frame(width: 460)
    }
}

struct SetupsView: View {
    @ObservedObject var store: PluginStore
    @State private var deleting = false
    @State private var showMatched = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                if let current = store.snapshot {
                    Picker(
                        "Saved setup",
                        selection: Binding(
                            get: { store.snapshot?.id ?? current.id },
                            set: {
                                store.selectedSetup = $0
                                showMatched = false
                            })
                    ) {
                        ForEach(store.setups) { item in Text(item.title).tag(item.id) }
                    }.labelsHidden().frame(maxWidth: 235)
                    Menu {
                        Button("Export setup…") { store.export(current) }.disabled(store.demo)
                        Button("Remove saved setup…", role: .destructive) { deleting = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .accessibilityLabel("Setup options")
                        .alert("Remove this saved setup?", isPresented: $deleting) {
                            Button("Cancel", role: .cancel) {}
                            Button("Remove", role: .destructive) { store.remove(current) }
                        } message: {
                            Text("This removes the saved list from this Mac. Your plugins will stay installed.")
                        }
                }
                Spacer(minLength: 8)
                Button {
                    store.importSetup()
                } label: {
                    Label("Import", systemImage: "square.and.arrow.down")
                }.buttonStyle(ActionStyle()).disabled(store.demo)
                Button {
                    store.namingSetup = true
                } label: {
                    Label("Save current", systemImage: "plus")
                }.buttonStyle(ActionStyle(solid: true)).disabled(
                    !store.usable || store.rows(.installed).isEmpty)
            }
            if let item = store.snapshot {
                let plan = MatchPlan(document: item.document, rows: store.all)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        summary(plan, item: item)
                        if !plan.eligible.isEmpty {
                            group(
                                "Ready to review",
                                note:
                                    "Select the skills you want. You can change the selection before installing.",
                                rows: plan.eligible, selectable: true)
                        }
                        if !plan.manual.isEmpty {
                            group(
                                "Set up in ChatGPT", note: "Review each app, connection or server in ChatGPT.",
                                rows: plan.manual)
                        }
                        if !plan.restricted.isEmpty {
                            group(
                                "Check availability",
                                note: "These entries need a plan, policy or installation check.",
                                rows: plan.restricted)
                        }
                        if !plan.unmatched.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("No exact match").font(.headline)
                                Text(
                                    "No account entry matched both the name and ID. These items cannot be selected."
                                ).font(.callout).foregroundStyle(Color.subdued)
                                ForEach(plan.unmatched) { entry in
                                    HStack {
                                        Text(entry.name).lineLimit(2)
                                        Spacer()
                                        Text("Unmatched").foregroundStyle(Color.ochre)
                                    }
                                }
                            }.padding(17).panel()
                        }
                        if !plan.installed.isEmpty {
                            DisclosureGroup(
                                "Already installed · \(plan.installed.count)", isExpanded: $showMatched
                            ) {
                                ForEach(plan.installed) { r in line(r, selectable: false) }
                            }.font(.headline).padding(16).panel()
                        }
                    }
                }
            } else {
                EmptyMessage(
                    icon: "square.and.arrow.down.on.square", title: "Save your first setup",
                    note:
                        "Save this account’s installed plugins, then open the list after switching accounts. You’ll see what’s missing and choose what to add."
                ).panel()
            }
        }.padding(.horizontal, 25).padding(.bottom, 20)
    }
    func summary(_ plan: MatchPlan, item: SavedSetup) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(plan.installed.count) of \(plan.total) installed").font(
                        .system(size: 23, weight: .bold, design: .rounded))
                    Text(
                        (store.report?.active.alias ?? "Current") + " compared with the setup saved "
                            + item.saved.formatted(date: .abbreviated, time: .shortened)
                    )
                    .font(.callout).foregroundStyle(Color.subdued)
                }
                Spacer()
                if !plan.eligible.isEmpty {
                    Button("Select \(plan.eligible.count) eligible") { store.select(plan.eligible) }
                        .buttonStyle(ActionStyle()).disabled(!store.usable)
                }
            }
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(
                        Array(
                            [
                                plan.installed.count, plan.eligible.count, plan.manual.count,
                                plan.restricted.count + plan.unmatched.count,
                            ].enumerated()), id: \.offset
                    ) { j, n in
                        Rectangle().fill([Color.sea, .iris, .ochre, .subdued][j]).frame(
                            width: geo.size.width * CGFloat(n) / CGFloat(max(1, plan.total)))
                    }
                }.clipShape(Capsule())
            }.frame(height: 8)
            HStack(spacing: 18) {
                key("Installed", plan.installed.count, .sea)
                key("Skills only", plan.eligible.count, .iris)
                key("Manual setup", plan.manual.count, .ochre)
                key("Other", plan.restricted.count + plan.unmatched.count, .subdued)
            }
        }.padding(20).panel()
    }
    func key(_ label: String, _ n: Int, _ tone: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(tone).frame(width: 7, height: 7)
            Text("\(n) " + label)
        }.font(.system(size: 12, weight: .medium))
    }
    func group(_ title: String, note: String, rows: [Listing], selectable: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text(note).font(.callout).foregroundStyle(Color.subdued)
            ForEach(rows) { r in line(r, selectable: selectable) }
        }.padding(17).panel()
    }
    func line(_ row: Listing, selectable: Bool) -> some View {
        HStack(spacing: 11) {
            if selectable {
                Toggle(
                    row.name,
                    isOn: Binding(get: { store.selected.contains(row.id) }, set: { _ in store.toggle(row) })
                ).labelsHidden()
                    .toggleStyle(.checkbox).disabled(!store.usable)
            }
            PluginIcon(row: row, size: 27)
            Button(row.name) { store.inspecting = row }.buttonStyle(.plain).font(
                .system(size: 13, weight: .medium))
            Spacer()
            StatePill(row: row)
            Button("Details") { store.inspecting = row }.buttonStyle(ActionStyle(slim: true))
        }.frame(minHeight: 34)
    }
}

struct HistoryView: View {
    @ObservedObject var store: PluginStore
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("The last 200 confirmed changes for this account. Reviewing alerts keeps this history intact.")
                .font(.system(size: 12.5)).foregroundStyle(Color.subdued)
            if store.history.isEmpty {
                EmptyMessage(
                    icon: "clock.arrow.circlepath", title: "History starts here",
                    note:
                        "New entries, missing installs and version changes will appear after the first complete scan."
                ).panel()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(store.history.enumerated()), id: \.offset) { i, entry in
                            if i > 0 { Divider().padding(.leading, 69) }
                            Button {
                                if let row = store.all.first(where: { $0.id == entry.id }) {
                                    store.inspecting = row
                                }
                            } label: {
                                HStack(spacing: 14) {
                                    let issue =
                                        entry.kind == "missing" || entry.kind == "unlisted"
                                        || entry.kind == "disabled"
                                    SymbolTile(
                                        icon: issue
                                            ? "minus.circle"
                                            : entry.kind == "version"
                                                ? "arrow.triangle.2.circlepath" : "plus.circle",
                                        tone: issue ? .ochre : entry.kind == "version" ? .iris : .sea)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(entry.name).font(.system(size: 14, weight: .semibold))
                                        Text(
                                            entry.label
                                                + (entry.kind == "version"
                                                    ? " · " + (entry.before ?? "?") + " → "
                                                        + (entry.after ?? "?") : "")
                                        )
                                        .font(.callout).foregroundStyle(Color.subdued)
                                    }
                                    Spacer()
                                    Text(
                                        Date(timeIntervalSince1970: entry.at).formatted(
                                            date: .abbreviated, time: .shortened)
                                    )
                                    .font(.system(size: 12)).foregroundStyle(Color.subdued)
                                }.padding(.horizontal, 18).frame(height: 69).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }.panel()
            }
        }.padding(.horizontal, 25).padding(.bottom, 20)
    }
}
