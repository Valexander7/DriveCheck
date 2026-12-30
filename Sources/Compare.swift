import Foundation

// Accept only the small subset of Google Drive v3 metadata used for comparison.
// Accept the snake_case fields from metadata connectors too. No URLs are followed.
struct Evidence {
    var id: String
    var size: Int64
    var digest: String

    static func digest(_ input: String) -> String? {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.utf8.count == 64,
            s.utf8.allSatisfy({
                (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
            })
        else { return nil }
        return s.lowercased()
    }
    static func parse(_ text: String) -> Self? {
        guard text.utf8.count <= 32768,
            let o = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
            let id = o["id"] as? String, !id.isEmpty, id.utf8.count <= 255,
            let sz = o["size"] as? String, sz.utf8.allSatisfy({ (48...57).contains($0) }),
            let size = Int64(sz), size >= 0,
            let raw = (o["sha256Checksum"] ?? o["sha256_checksum"]) as? String, let hash = digest(raw)
        else { return nil }
        if let trashed = o["trashed"] {
            guard let n = trashed as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID(), !n.boolValue else {
                return nil
            }
        }
        if let alt = o["sha256_checksum"] as? String, digest(alt) != hash { return nil }
        return Evidence(id: id, size: size, digest: hash)
    }
}

enum Comparison: String {
    case matched, different, noID, wrongItem, noEvidence, invalidSource, sizeChanged
    static func check(file: Item, original: String, drive: String) -> Self {
        guard let id = file.driveID, !id.isEmpty else { return .noID }
        guard let digest = Evidence.digest(original) else { return .invalidSource }
        guard let metadata = Evidence.parse(drive) else { return .noEvidence }
        guard metadata.id == id else { return .wrongItem }
        guard metadata.size == file.logical else { return .sizeChanged }
        return metadata.digest == digest ? .matched : .different
    }
    var shouldMarkRow: Bool { self == .matched || self == .different || self == .sizeChanged }
    var title: String {
        switch self {
        case .matched: return "Fingerprints match"
        case .different: return "Fingerprints differ"
        case .noID: return "Drive ID unavailable"
        case .wrongItem: return "Different Drive item"
        case .noEvidence: return "Check the Drive details"
        case .invalidSource: return "Check the original fingerprint"
        case .sizeChanged: return "Sizes differ"
        }
    }
    var detail: String {
        switch self {
        case .matched:
            return
                "Drive’s reported fingerprint agrees with the original you supplied. The file ID and size also match. This covers only that version."
        case .different: return "The supplied SHA-256 values disagree. Keep both copies and check the version."
        case .wrongItem: return "This metadata belongs to a different file. Use the selected item’s Drive ID."
        case .noID: return "Drive didn’t provide a usable file ID. Upload remains unverified."
        case .noEvidence:
            return
                "Use a Drive metadata record with id, size in bytes and sha256Checksum. Some file types have no fingerprint."
        case .invalidSource: return "Use the 64 characters of the SHA-256 recorded before upload."
        case .sizeChanged: return "Drive reports a different byte count. Keep the original and check the version."
        }
    }
}

struct Summary: Encodable {
    var files: Int
    var folders: Int
    var fileBytes: Int64
    var allocatedBytes: Int64
    var onlineOnly: Int
    var partlyStored: Int
    var mixedAllocatedBytes: Int64
    var filesUsingSpace: Int
    var incomplete: Bool
    var skipped: Omissions
    var guardEnabled: Bool
    init(_ r: ResultSet) {
        files = r.files.count
        folders = r.directories
        fileBytes = r.totalBytes
        allocatedBytes = r.totalAllocated
        onlineOnly = r.onlineCount
        partlyStored = r.mixedCount
        mixedAllocatedBytes = r.files.lazy.filter { $0.storage == .mixed }.reduce(0) { $0 + $1.allocated }
        filesUsingSpace = r.files.filter { $0.allocated > 0 }.count
        incomplete = r.omitted.incomplete
        skipped = r.omitted
        guardEnabled = r.guarded
    }
}
