import Foundation

@main struct PageChecks {
    static func main() throws {
        let demo = ExampleCatalog.make()
        let base = demo.active.rows.first { $0.name == "Capture" }!
        let link = "https://chatgpt.com/plugins/example"
        func variant(
            id: String = "sample-0", name: String = "Capture", slug: String = "capture", url: String? = nil,
            state: String = "Installed"
        ) -> Listing {
            let info = ListingDetails(
                link: url ?? link, detailVersion: nil, apps: 1, hooks: 0, tasks: 0, templates: 0, servers: 0,
                skills: 1)
            return Listing(
                id: id, slug: slug, name: name, info: base.info, source: "Directory", state: state,
                version: "1", local: "1",
                policy: "INSTALLED_BY_DEFAULT", installed: true, enabled: state == "Installed", batch: false,
                duplicate: false, detail: info, notes: [])
        }
        let first = variant()
        precondition(first.page?.absoluteString == link && first.versionNote != nil)
        precondition(first.included && first.detail?.summary == "1 app · 1 skill")
        precondition(!variant(state: "Disabled").included)
        precondition(
            variant(name: "Another").page == nil && variant(slug: "another").page == nil
                && variant(id: "other").page == nil)
        let notMatched = variant(url: "https://chatgpt.com/plugins/unnamed")
        precondition(notMatched.page == nil && notMatched.suppliedPage != nil)
        for url in [
            "https://chatgpt.com/plugins/..", "https://chatgpt.com/plugins/%2e%2e",
            "https://chatgpt.com/other/x", "https://chatgpt.com.example.com/plugins/x",
            "https://someone@chatgpt.com/plugins/x", "file:///path",
            "https://chatgpt.com/plugins/y?unknown=yes",
        ] {
            precondition(variant(url: url).suppliedPage == nil)
        }
        let setup = SetupDocument(rows: demo.other[0].rows)
        let exported = try setup.encoded
        let text = String(decoding: exported, as: UTF8.self)
        precondition(
            !text.contains("email") && !text.contains("Studio") && !text.contains("sample-b")
                && !text.contains("workspace"))
        let imported = try SetupDocument.parse(exported)
        precondition(setup == imported)
        let plan = MatchPlan(document: imported, rows: demo.active.rows)
        precondition(
            plan.total == 11 && plan.installed.count == 7 && plan.eligible.count == 2 && plan.manual.count == 1
                && plan.restricted.count == 1)
        precondition(plan.eligible.allSatisfy { $0.batch && !$0.installed })
        for bad in [
            #"{"format":2,"plugins":[]}"#,
            #"{"format":1,"plugins":[{"id":"a","name":"A"},{"id":"a","name":"B"}]}"#,
            #"{"format":1,"plugins":[{"id":"bad/id","name":"A"}]}"#,
            #"{"format":1,"plugins":[{"id":"ok","name":"\u202eexample"}]}"#,
        ] {
            precondition((try? SetupDocument.parse(Data(bad.utf8))) == nil)
        }
        precondition((try? SetupDocument.parse(Data(repeating: 65, count: 524289))) == nil)
        let mismatch = try SetupDocument.parse(
            Data(
                #"{"format":1,"plugins":[{"id":"sample-3","name":"Some other tool","url":"anything","batch":true}]}"#
                    .utf8))
        let safe = MatchPlan(document: mismatch, rows: demo.active.rows)
        precondition(safe.eligible.isEmpty && safe.unmatched.count == 1)
        let csv = String(
            decoding: InventoryExport.csv([variant(name: " =example"), variant(name: "a\"b,c")]), as: UTF8.self)
        precondition(csv.contains("' =example") && csv.contains("a\"\"b,c"))
        print("Public-page binding, import validation, setup matching, CSV escaping and default states passed.")
    }
}
