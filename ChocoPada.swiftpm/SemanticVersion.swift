/// Three numeric release components. Older JSON files stored just the major number.
struct SemanticVersion: Codable, Comparable, CustomStringConvertible, Sendable {
    let major: Int
    let minor: Int
    let patch: Int

    init(_ major: Int, _ minor: Int, _ patch: Int) {
        precondition(major >= 0 && minor >= 0 && patch >= 0)
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    var description: String { "\(major).\(minor).\(patch)" }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let legacy = try? value.decode(Int.self), legacy > 0 {
            self.init(legacy, 0, 0)
            return
        }
        let text = try value.decode(String.self)
        let parts = text.split(separator: ".", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3,
              let major = Int(parts[0]), let minor = Int(parts[1]), let patch = Int(parts[2]),
              major >= 0, minor >= 0, patch >= 0, text == "\(major).\(minor).\(patch)" else {
            throw DecodingError.dataCorruptedError(in: value, debugDescription: "Expected X.Y.Z")
        }
        self.init(major, minor, patch)
    }

    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        try value.encode(description)
    }
}
