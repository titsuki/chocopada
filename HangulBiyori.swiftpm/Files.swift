import Foundation

enum Files {
    static var bundle: Bundle {
        #if SWIFT_PACKAGE
        return Bundle.module
        #else
        return Bundle.main
        #endif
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

    static func resource(_ name: String, _ ext: String) throws -> URL {
        guard let url = bundle.url(forResource: name, withExtension: ext)
            ?? bundle.url(forResource: name, withExtension: ext, subdirectory: "Resources")
        else { throw AppProblem("同梱ファイルが見つかりません。\(name).\(ext)") }
        return url
    }
    static func json<T: Decodable>(_ name: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(contentsOf: resource(name,"json")))
    }
}
