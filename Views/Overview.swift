import SwiftUI

struct Overview: View {
    @ObservedObject var store: PluginStore
    var body: some View {
        let all = store.rows(.all)
        let installed = store.rows(.installed)
        let available = store.rows(.available)
        let changes = store.rows(.changes)
        let missing = changes.filter(\.missing)
        let new = changes.filter(\.newlySeen)
        let attention = !missing.isEmpty || !new.isEmpty || !changes.isEmpty
        let featured =
            (attention
                ? changes.sorted { a, b in (a.missing ? 0 : 1, a.name) < (b.missing ? 0 : 1, b.name) }
                : available)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SummaryPanel(
                    store: store, total: all.count, installed: installed.count, available: available.count,
                    other: store.rows(.other).count)
                HStack(spacing: 14) {
                    action(
                        "Save this setup",
                        installed.isEmpty
                            ? "No active installs yet" : "Remember \(installed.count) installed plugins",
                        icon: "square.and.arrow.down", tone: .iris
                    ) {
                        store.namingSetup = true
                    }.disabled(!store.usable || installed.isEmpty)
                    if let other = store.other {
                        let here = Set(installed.map(\.id))
                        let missing = other.rows.filter { $0.directory && $0.active && !here.contains($0.id) }
                        action(
                            "Compare accounts",
                            missing.isEmpty
                                ? "No installs missing here"
                                : "\(missing.count) from \(other.alias) missing here",
                            icon: "rectangle.split.2x1", tone: .sea
                        ) {
                            store.choose(.compare, filter: missing.isEmpty ? .different : .missing)
                        }
                    } else {
                        action(
                            "Compare accounts", "How to add your second account", icon: "rectangle.split.2x1",
                            tone: .sea
                        ) { store.choose(.compare) }
                    }
                }
                HStack(spacing: 8) {
                    Text(attention ? "Changes to review" : "Available to add").font(
                        .system(size: 17, weight: .bold)
                    ).tracking(-0.4)
                    if !featured.isEmpty {
                        Text(String(featured.count)).font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color.subdued).padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Color.edge.opacity(0.7), in: Capsule())
                    }
                    Spacer()
                    Button {
                        store.choose(attention ? .changes : .available)
                    } label: {
                        HStack(spacing: 4) {
                            Text("See all")
                            Image(systemName: "arrow.right").font(.caption)
                        }
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.iris)
                    }.buttonStyle(.plain)
                }.padding(.top, 3)
                if featured.isEmpty {
                    EmptyMessage(
                        icon: "checkmark", title: "Nothing waiting",
                        note: "Find new checks for additions to the catalog."
                    ).panel()
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(featured.prefix(4).enumerated()), id: \.element.id) { index, row in
                            if index > 0 { Divider().padding(.leading, 68) }
                            Button {
                                store.inspecting = row
                            } label: {
                                HStack(spacing: 12) {
                                    PluginIcon(row: row, size: 34)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(row.name).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                                        Text(row.info.isEmpty ? row.setup : row.info).font(.system(size: 12))
                                            .lineLimit(1).foregroundStyle(Color.subdued)
                                    }
                                    Spacer(minLength: 10)
                                    if attention {
                                        Text(row.notes.joined(separator: " • ")).lineLimit(1)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(
                                                row.missing
                                                    ? Color.ochre : row.newlySeen ? Color.sea : Color.iris)
                                    } else {
                                        Text(row.batch ? "Skills only" : row.setup).font(
                                            .system(size: 11.5, weight: .medium)
                                        ).foregroundStyle(Color.subdued)
                                    }
                                    Image(systemName: "chevron.right").font(.caption.weight(.bold))
                                        .foregroundStyle(Color.subdued)
                                }.padding(.horizontal, 17).frame(height: 62).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }.panel().padding(.top, -7)
                }
            }.padding(.horizontal, 25).padding(.bottom, 26)
        }
    }
    func action(_ title: String, _ caption: String, icon: String, tone: Color, perform: @escaping () -> Void)
        -> some View
    {
        Button(action: perform) {
            HStack(spacing: 12) {
                SymbolTile(icon: icon, tone: tone, size: 40)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Text(caption).font(.system(size: 12)).lineLimit(2).foregroundStyle(Color.subdued)
                }
                Spacer(minLength: 2)
                Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(
                    Color.subdued)
            }.padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 82).panel().contentShape(
                Rectangle())
        }.buttonStyle(.plain)
    }
}
private struct SummaryPanel: View {
    @ObservedObject var store: PluginStore
    let total, installed, available, other: Int
    var body: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    Circle().fill(store.failed ? Color.goldGlow : Color.mintGlow).frame(width: 7, height: 7)
                    Text(store.failed ? "LAST SAVED CATALOG" : "OPENAI PLUGINS")
                        .font(.system(size: 10.5, weight: .bold)).tracking(1.3).foregroundStyle(
                            Color.white.opacity(0.84))
                }.padding(.bottom, 11)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(String(installed)).font(.system(size: 47, weight: .bold, design: .rounded))
                        .monospacedDigit().tracking(-1.4)
                    Text("installed").font(.system(size: 28, weight: .semibold)).tracking(-0.8)
                }.lineLimit(1).minimumScaleFactor(0.8)
                Text(
                    store.preparing
                        ? "Reading the rest of your account catalog…"
                        : "Checked " + (store.report?.active.time ?? "")
                )
                .font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.72)).padding(.top, 6).padding(
                    .bottom, 22)
                HStack(spacing: 21) {
                    stat("Installed", installed, .mintGlow, .installed)
                    stat("Available", available, .lilac, .available)
                    stat("Other status", other, .goldGlow, .other)
                }
            }.padding(.leading, 28)
            Spacer(minLength: 0)
            Button {
                store.choose(.all)
            } label: {
                ZStack {
                    Distribution(counts: [installed, available, other])
                    VStack(spacing: 0) {
                        Text(String(total)).font(.system(size: 36, weight: .semibold, design: .rounded))
                            .tracking(-1.2)
                        Text("in catalog").font(.system(size: 11.5, weight: .medium)).foregroundStyle(
                            Color.white.opacity(0.74))
                    }
                }.frame(width: 180, height: 180).contentShape(Circle())
            }.buttonStyle(.plain).padding(.trailing, 39).accessibilityLabel("All \(total) plugins")
        }.frame(height: 222).foregroundStyle(.white)
            .background {
                ZStack {
                    LinearGradient(
                        colors: [
                            Color(red: 0.082, green: 0.091, blue: 0.20),
                            Color(red: 0.15, green: 0.15, blue: 0.32),
                            Color(red: 0.21, green: 0.16, blue: 0.42),
                        ], startPoint: .topLeading, endPoint: .bottomTrailing)
                    RadialGradient(
                        colors: [Color.violet.opacity(0.60), .clear], center: UnitPoint(x: 0.84, y: 0.06),
                        startRadius: 1, endRadius: 357)
                    RadialGradient(
                        colors: [Color.mintGlow.opacity(0.18), .clear], center: UnitPoint(x: 1.05, y: 1.02),
                        startRadius: 10, endRadius: 270)
                    Canvas { ctx, size in
                        let p = CGPoint(x: size.width - 129, y: size.height / 2)
                        for j in 0..<12 {
                            let rad = CGFloat(j) * 17 + 97
                            ctx.stroke(
                                Path(
                                    ellipseIn: CGRect(
                                        x: p.x - rad, y: p.y - rad, width: 2 * rad, height: 2 * rad)),
                                with: .color(.white.opacity(0.065 - Double(j) * 0.004)), lineWidth: 0.8)
                        }
                    }
                }
            }.clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
    }
    func stat(_ title: String, _ count: Int, _ color: Color, _ section: SectionID) -> some View {
        Button {
            store.choose(section)
        } label: {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(String(count)).font(.system(size: 14, weight: .semibold, design: .rounded))
                Text(title).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.83))
            }.lineLimit(1).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
struct Distribution: View {
    let counts: [Int]
    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2
            let total = counts.reduce(0, +)
            for i in 0..<90 {
                let t = Double(i) * 2 * Double.pi / 90
                let edge = i % 5 == 0 ? r - 3 : r - 5
                let inner = r - 10
                var p = Path()
                p.move(to: CGPoint(x: center.x + inner * cos(t), y: center.y + inner * sin(t)))
                p.addLine(to: CGPoint(x: center.x + edge * cos(t), y: center.y + edge * sin(t)))
                ctx.stroke(p, with: .color(.white.opacity(i % 5 == 0 ? 0.54 : 0.24)), lineWidth: 1)
            }
            let colors: [Color] = [.mintGlow, .lilac, .goldGlow]
            var position = 0.0
            let bands = counts.filter { $0 > 0 }.count
            for (index, count) in counts.enumerated() where count > 0 {
                let fraction = Double(count) / Double(max(1, total))
                let start = position * 2 * Double.pi - Double.pi / 2
                let end = start + fraction * 2 * Double.pi
                let gap = bands > 1 ? min(0.039, (end - start) / 5) : 0
                var p = Path()
                p.addArc(
                    center: center, radius: r - 23, startAngle: .radians(start + gap),
                    endAngle: .radians(end - gap), clockwise: false)
                ctx.stroke(p, with: .color(colors[index]), style: StrokeStyle(lineWidth: 14, lineCap: .butt))
                position += fraction
            }
        }.accessibilityHidden(true)
    }
}
