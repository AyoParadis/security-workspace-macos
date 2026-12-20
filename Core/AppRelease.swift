import Foundation

struct AppRelease: Equatable {
    static let repository = "https://github.com/AyoParadis/security-workspace-macos"
    static let endpoint = URL(
        string: "https://api.github.com/repos/AyoParadis/security-workspace-macos/releases/latest")!
    let tag: String
    var url: URL { URL(string: "\(Self.repository)/releases/tag/\(tag)")! }
    var prompt: String {
        """
        Update Security Workspace from \(Self.repository) to release \(tag). Verify the tag and build that exact version.
        Preserve my local edits, review history, bundle ID and signing team. Read the README and inspect the scripts first.
        Follow “Agent installation” with all entitlements enabled. Run the tests and verify signing.
        Ask before quitting or replacing the app or changing my Apple account. Never ask me to paste secrets.
        Confirm the installed version and launch the app. Tell me what passed and what still needs my attention.
        """
    }

    private struct Response: Decodable {
        let tag_name: String
        let draft, prerelease: Bool
    }

    private static func components(_ value: String) throws -> [Int] {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count) else { throw URLError(.cannotParseResponse) }
        var result = try parts.map { part in
            guard let number = Int(part), number >= 0, String(number) == part, part.count <= 8 else {
                throw URLError(.cannotParseResponse)
            }
            return number
        }
        if result.count == 2 { result.append(0) }
        return result
    }

    static func update(from data: Data, installed: String) throws -> AppRelease? {
        let release = try JSONDecoder().decode(Response.self, from: data)
        guard !release.draft, !release.prerelease else { throw URLError(.badServerResponse) }
        let tag = release.tag_name
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        guard try components(installed).lexicographicallyPrecedes(components(version)) else { return nil }
        return AppRelease(tag: tag)
    }

    static func latest(installed: String) async throws -> AppRelease? {
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("Security-Workspace", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.url == endpoint else { throw URLError(.badServerResponse) }
        if [403, 429].contains(http.statusCode) { throw URLError(.resourceUnavailable) }
        guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try update(from: data, installed: installed)
    }
}
