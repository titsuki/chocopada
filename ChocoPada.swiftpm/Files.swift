import Foundation

enum Files {
    // Playgrounds may place resources in the app itself. SwiftPM may put
    // them in a child bundle. Do not require a generated Bundle.module.
    // Both the UI and the recognition actor load these immutable resources.
    nonisolated static var bundle: Bundle { resourceBundle(in: .main) }

    nonisolated private static func resourceBundle(in app: Bundle) -> Bundle {
        if lookup("Labels", "json", in: app) != nil { return app }
        guard let root = app.resourceURL,
              let children = try? FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
              ) else { return app }
        for child in children where ["bundle", "resources"].contains(child.pathExtension) {
            if let candidate = Bundle(url: child), lookup("Labels", "json", in: candidate) != nil {
                return candidate
            }
        }
        return app
    }

    nonisolated private static func lookup(_ name: String, _ ext: String, in bundle: Bundle) -> URL? {
        bundle.url(forResource: name, withExtension: ext)
            ?? bundle.url(forResource: name, withExtension: ext, subdirectory: "Resources")
    }

    static func workbooks(in bundle: Bundle = bundle) -> (packs: [Workbook], warnings: [String]) {
        let urls = [nil, "Resources"].flatMap {
            bundle.urls(forResourcesWithExtension: "json", subdirectory: $0) ?? []
        }.map { $0 as URL }.filter { $0.lastPathComponent.hasSuffix(".pack.json") }
        var packs = [Workbook](), warnings = [String]()
        for url in Set(urls).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            do {
                let pack = try Workbook.read(url)
                guard !packs.contains(where: { $0.id == pack.id }) else { throw AppProblem("問題集IDが重複しています。") }
                packs.append(pack)
            } catch { warnings.append("\(url.lastPathComponent)　\(error.localizedDescription)") }
        }
        return (packs, warnings)
    }

    nonisolated static func resource(_ name: String, _ ext: String) throws -> URL {
        guard let url = lookup(name, ext, in: bundle)
        else { throw AppProblem("同梱ファイルが見つかりません。\(name).\(ext)") }
        return url
    }
    nonisolated static func json<T: Decodable>(_ name: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(contentsOf: resource(name,"json")))
    }
}
