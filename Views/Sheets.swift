import SwiftUI

struct HelpView: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("How Plugin Check works").font(.title2.bold())
            block(
                "Check now",
                "Reads the signed-in Codex account and its installed plugins. Switch in ChatGPT and use the eye by your account to verify the email. A new account gets a full scan. If the email stays the same, the Mac CLI still sees the previous login."
            )
            block(
                "Find new",
                "Checks the full directory. Monitoring refreshes the directory on account switches and daily while running. Use this after a plan change or a possible removal. New means first seen here, which can reflect a change in access."
            )
            block(
                "Keep on both",
                "Stars follow you across accounts. Save a setup to compare your enabled plugins later or export it as a list of names and IDs. Importing a list never installs plugins."
            )
            block(
                "Account and web listings",
                "Click a plugin name for details. Web appears only for previously matched pages. Default tools may be absent from public search."
            )
            block(
                "Choose your installs",
                "Select skills-only plugins and review them before installing. For app connections, check your account and permissions in ChatGPT. Start a new Codex conversation after installing."
            )
            block(
                "On this Mac",
                "This list separates bundled and runtime components from account plugins. Search for OpenAI to see everything, or try OpenAI Capture to narrow the results."
            )
            HStack {
                Link(
                    "Official plugin guide",
                    destination: URL(string: "https://help.openai.com/en/articles/20001256-plugins-in-chatgpt")!
                )
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(width: 565)
    }
    func block(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).fontWeight(.semibold)
            Text(body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
struct ListingInfo: View {
    let row: Listing
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    private var video: Bool { row.slug == "video-tool" && row.name == "Video Understanding" }
    private var notes: String {
        if row.id.hasPrefix("sample-") {
            return "This example uses fictional account data. Plugin actions are disabled."
        }
        if !row.directory {
            if row.active {
                return
                    "Codex reports this component enabled on this Mac. Desktop components are separate from account plugins."
            }
            if row.slug == "latex" && row.source == "Desktop" && row.state == "Available" {
                return
                    "Look for LaTeX in the desktop Plugins tab. If you choose to install it from Terminal, the bundled package is latex@openai-bundled."
            }
            return "Check this component in the desktop Plugins tab. It stays separate from account setups."
        }
        if row.included && video {
            return
                "Attach a video in ChatGPT and ask what happens at a timestamp, or what you can hear. This account already includes Video Understanding."
        }
        if row.included { return "Codex includes this plugin by default. You don’t need to install it again." }
        if row.state == "Default · absent" {
            return
                "Codex marks this as a default plugin, but reports no installation on this account. Use Find new to check again."
        }
        if row.state == "Installed" {
            return "Codex reports this plugin installed and enabled. Connected services may still need sign-in."
        }
        if row.state == "Available" && row.batch {
            return
                "To install, select this plugin in Available and use Review & install. You’ll confirm your choices first."
        }
        if row.state == "Available" {
            return
                "To review setup, search for this name in ChatGPT’s Plugins tab and check that the publisher is OpenAI. Availability can differ by account."
        }
        if row.state == "Plan restricted" {
            return
                "The account catalog reports that this plan is ineligible. A web listing alone doesn’t grant access."
        }
        if row.state == "Not listed" {
            return "This is a previous account record. The most recent full scan did not list this plugin."
        }
        return "Use Find new to refresh the latest installation and availability information."
    }
    private var webNotes: String {
        guard let check = row.audit else {
            return
                "Use this local record to review the plugin. Its account status is independent of a public listing."
        }
        if row.page != nil {
            return
                "The page matched this name and the OpenAI publisher on \(check.date). The browser may use another account."
        }
        return "The signed-in catalog and public search can differ."
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(row.name).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Text(row.statusText).font(.callout.weight(.medium)).foregroundStyle(
                    row.state == "Installed" ? Color(nsColor: .systemGreen) : Color.secondary)
            }
            if !row.info.isEmpty {
                Text(row.info).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .lineLimit(3)
            }
            Text(notes).fixedSize(horizontal: false, vertical: true)
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 7) {
                GridRow {
                    Text("Publisher").foregroundStyle(.secondary)
                    Text("OpenAI")
                }
                if let local = row.local, row.installed {
                    GridRow {
                        Text("On this Mac").foregroundStyle(.secondary)
                        Text(local).textSelection(.enabled)
                    }
                }
                if let version = row.version {
                    GridRow {
                        Text(row.directory ? "Account catalog" : "Mac catalog").foregroundStyle(.secondary)
                        Text(version).textSelection(.enabled)
                    }
                }
                if let d = row.detail, !d.summary.isEmpty {
                    GridRow {
                        Text("Includes").foregroundStyle(.secondary)
                        Text(d.summary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                GridRow {
                    Text("Package").foregroundStyle(.secondary)
                    Text(row.slug).font(.body.monospaced()).textSelection(.enabled)
                }
                GridRow {
                    Text("Catalog ID").foregroundStyle(.secondary)
                    Text(row.id).font(.caption.monospaced()).lineLimit(1).minimumScaleFactor(0.8).textSelection(
                        .enabled
                    ).help(row.id)
                }
            }
            if let note = row.versionNote {
                Label(note, systemImage: "info.circle").font(.callout).fixedSize(
                    horizontal: false, vertical: true)
            }
            Divider()
            VStack(alignment: .leading, spacing: 5) {
                Text(row.page != nil ? "ChatGPT web page" : "No verified web page").fontWeight(.semibold)
                Text(webNotes).font(.callout).foregroundStyle(.secondary).fixedSize(
                    horizontal: false, vertical: true)
            }
            HStack {
                Button(copied ? "Name copied" : "Copy name") {
                    NSPasteboard.general.clearContents()
                    copied = NSPasteboard.general.setString(row.name, forType: .string)
                }
                if let url = row.page {
                    Link("View on ChatGPT ↗", destination: url)
                } else if row.directory && row.state == "Available" && !row.batch
                    && !row.id.hasPrefix("sample-")
                {
                    Link("Browse plugins ↗", destination: URL(string: "https://chatgpt.com/plugins")!)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 555)
    }
}
struct ConfirmView: View {
    @ObservedObject var store: PluginStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(store.demo ? "Demo selection" : "Install \(store.selectedRows.count) selected plugins?").font(
                .title2.bold())
            Text(store.report?.email ?? "").fontWeight(.semibold)
            if let workspace = store.report?.workspace, !workspace.isEmpty {
                Text(workspace).foregroundStyle(.secondary)
            }
            Text(
                store.demo
                    ? "Sample selections cannot change your plugins."
                    : "These skills can change how Codex performs tasks. Verify the account and keep it active while installing. If an install stops, earlier successes are kept."
            ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(store.selectedRows) { r in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(r.name).fontWeight(.semibold)
                                Text(r.info).font(.callout).foregroundStyle(.secondary).fixedSize(
                                    horizontal: false, vertical: true)
                            }
                            Spacer()
                            if let link = r.page { Link("Review", destination: link) }
                        }
                        Divider()
                    }
                }
            }.frame(height: min(300, CGFloat(store.selectedRows.count) * 82))
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Install selected") {
                    dismiss()
                    store.scan("install")
                }.buttonStyle(.borderedProminent).disabled(
                    store.selectedRows.isEmpty || store.demo || !store.usable)
            }
        }.padding(25).frame(width: 520)
    }
}

private struct LoginPreference: View {
    let service: StartAtLogin?
    let watching: Bool
    @State private var status: StartAtLogin.Status?
    @State private var changeFailed = false

    private var hint: String {
        if service == nil { return "Startup is unavailable in the demo." }
        if changeFailed { return "Couldn’t change startup. Check the permissions on your LaunchAgents folder." }
        switch status {
        case .misplaced:
            return "Move Plugin Check.app to Applications and open it there to enable startup."
        case .conflict:
            return "A different login item uses this filename. Plugin Check left it untouched."
        case .inaccessible:
            return "Couldn’t read your LaunchAgents folder. Check its permissions and reopen this panel."
        case .off:
            return "Turn this on to open Plugin Check quietly when you sign in to your Mac."
        case .on:
            return watching
                ? "Set for your next Mac sign-in. Quitting keeps it closed until then."
                : "Startup leaves automatic checks paused. Turn on watching to resume alerts."
        case nil:
            return "Checking startup settings…"
        }
    }

    private func update(_ enabled: Bool) {
        guard let service, status?.editable == true else { return }
        do {
            try service.setEnabled(enabled)
            changeFailed = false
        } catch {
            changeFailed = true
        }
        status = service.status
        if status?.editable != true { changeFailed = false }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Toggle(
                "Start in the background at login",
                isOn: Binding(get: { status == .on }, set: update)
            ).toggleStyle(.switch).disabled(status?.editable != true)
            Text(hint).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { status = service?.status }
    }
}

struct WatchSettings: View {
    @ObservedObject var store: PluginStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Label("Automatic checks", systemImage: "bell.badge").font(.title2.bold())
            Toggle(
                "Watch for account switches",
                isOn: Binding(get: { store.watching }, set: { store.setMonitoring($0) })
            ).toggleStyle(.switch)
            Text(
                "Checks run when you switch accounts and daily while the app is running. The first scan for each account stays quiet. You can close the window and reopen it from the Dock."
            ).fixedSize(horizontal: false, vertical: true)
            LoginPreference(service: store.demo ? nil : .current, watching: store.watching)
            Toggle(
                "Show Plugin Check in the menu bar",
                isOn: Binding(get: { store.showMenu }, set: { store.setMenu($0) })
            ).toggleStyle(.switch)
            Divider()
            HStack {
                Text("Mac notifications").fontWeight(.semibold)
                Spacer()
                Text(store.watching ? store.notificationStatus : "Paused").foregroundStyle(.secondary)
            }
            Text(
                "Alerts group new listings, missing installations and listings that disappear. They use your account number."
            ).fixedSize(horizontal: false, vertical: true)
            Toggle(
                "Hide plugin names in future alerts",
                isOn: Binding(get: { store.hideNames }, set: { store.setHideNames($0) })
            ).toggleStyle(.switch)
            HStack {
                if store.notificationStatus == "Permission needed" {
                    Button("Allow notifications…") { store.monitor?.refreshPermission(ask: true) }.disabled(
                        !store.watching)
                }
                Button("Notification settings…") {
                    if let url = URL(
                        string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
                    {
                        NSWorkspace.shared.open(url)
                    }
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.frame(width: 465).padding(26)
    }
}
