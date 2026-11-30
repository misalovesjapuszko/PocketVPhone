import Foundation

/// Portable part of the IPSW entry point. Identity comes from BuildManifest,
/// never from the file's name or from the physical host device.
struct IPSWMetadata: Equatable, Sendable {
    struct Profile: Equatable, Sendable, Identifiable {
        let id: String
        let board: String
    }

    let version: String
    let build: String
    let productTypes: [String]
    let boards: Set<String>

    init(data: Data) throws {
        guard let manifest = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let version = manifest["ProductVersion"] as? String, !version.isEmpty,
              let build = manifest["ProductBuildVersion"] as? String, !build.isEmpty,
              let products = manifest["SupportedProductTypes"] as? [String], !products.isEmpty,
              let identities = manifest["BuildIdentities"] as? [[String: Any]] else {
            throw Failure.invalidManifest
        }
        let boards = Set(identities.compactMap {
            (($0["Info"] as? [String: Any])?["DeviceClass"] as? String)?.lowercased()
        })
        guard !boards.isEmpty, products.allSatisfy({ !$0.isEmpty }) else { throw Failure.invalidManifest }
        self.version = version
        self.build = build
        productTypes = products
        self.boards = boards
    }

    /// Callers resolve product aliases using the engine's own device catalog.
    /// A known product without its board identity is not a usable source.
    func candidates(_ profiles: [Profile]) -> [Profile] {
        var seen = Set<String>()
        return profiles.filter { boards.contains($0.board.lowercased()) && seen.insert($0.id).inserted }
    }

    enum Failure: Error, LocalizedError {
        case invalidManifest
        var errorDescription: String? { "This file does not contain a valid restore firmware manifest." }
    }
}
