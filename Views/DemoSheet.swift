import SwiftUI

struct DemoSheet: View {
    @Environment(\.dismiss) var dismiss
    @StateObject private var sample = PluginStore(ExampleCatalog.make())
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Interactive demo • Fictional account data", systemImage: "wand.and.stars").font(
                    .callout.weight(.semibold))
                Spacer()
                Button("Exit demo") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(12)
            ContentView(store: sample)
        }.frame(width: 1000, height: 724)
    }
}
