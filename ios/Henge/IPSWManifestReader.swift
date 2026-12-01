import Foundation
import VPhoneArchiveKit

/// Reads only `BuildManifest.plist` from an IPSW.
///
/// Current Apple IPSWs are ZIP64 archives: the central directory sits past
/// 4 GiB and the manifest can come after multi-gigabyte members. libzip is
/// already linked for the restore stack, so the app registers `zipMember` as
/// VPhoneArchiveReader's first-choice member reader; libarchive remains the
/// fallback. Nothing here extracts firmware or scans the whole archive.
enum IPSWManifestReader {
    static let member = "BuildManifest.plist"
    static let maxBytes = 32 << 20

    static func data(from url: URL) throws -> Data {
        let data = try VPhoneArchiveReader.readMember(member, from: url)
        guard !data.isEmpty, data.count <= maxBytes else { throw Failure.invalid }
        return data
    }

    /// One member through libzip's central-directory path. The app installs
    /// this as `VPhoneArchiveReader.memberReader` at launch.
    static func zipMember(_ member: String, from url: URL) throws -> Data {
        var pointer: UnsafeMutableRawPointer?
        var count = 0
        var message = [CChar](repeating: 0, count: 512)

        let status = message.withUnsafeMutableBufferPointer { buffer in
            url.path.withCString { path in
                member.withCString { name in
                    henge_zip_read_member(path, name, &pointer, &count, buffer.baseAddress, buffer.count)
                }
            }
        }

        guard status == 0, let pointer else {
            let reason = String(cString: message)
            throw Failure.zip(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              ? "unknown libzip error" : reason)
        }
        defer { henge_zip_free(pointer) }
        guard count > 0, count <= maxBytes else { throw Failure.invalid }
        return Data(bytes: pointer, count: count)
    }

    enum Failure: Error, LocalizedError {
        case invalid
        case zip(String)

        var errorDescription: String? {
            switch self {
            case .invalid:
                return "This IPSW does not contain a usable \(IPSWManifestReader.member)."
            case .zip(let reason):
                return "Could not read \(IPSWManifestReader.member) from this IPSW (\(reason)). The download may be incomplete or damaged."
            }
        }
    }
}
