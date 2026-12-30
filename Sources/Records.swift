import Foundation

enum Problem: String, Error, Codable {
    case guardFailed, invalid, unavailable, placeholder, blocked, stopped, changed, malformed, tooLarge
    var message: String {
        switch self {
        case .guardFailed: return "Couldn’t enable download protection. The scan was blocked."
        case .invalid: return "Choose an existing folder inside Google Drive. Links and shortcuts are skipped."
        case .unavailable: return "This location is unavailable. Check that Google Drive is running and try again."
        case .placeholder: return "This folder is online only. DriveCheck skipped it to avoid a download."
        case .blocked: return "The protected scanner couldn’t run. No unprotected scan was attempted."
        case .stopped: return "Scan stopped. No results were saved."
        case .changed: return "The selection changed. Scan the folder again before comparing."
        case .malformed: return "Check the recording details and the Google Drive metadata."
        case .tooLarge: return "Choose a smaller folder to see all of its files."
        }
    }
}

enum Mode: String, Codable { case scan, browse, identity, accounts }
enum Storage: String, Codable {
    case empty, online, mixed, local, unknown
    var label: String {
        switch self {
        case .online: return "Online only"
        case .mixed: return "Online with local space"
        case .local: return "On this Mac"
        case .empty: return "Empty file"
        case .unknown: return "Unclear"
        }
    }
    static func identify(_ bytes: Int64, _ allocated: Int64, _ dataless: Bool) -> Self {
        if dataless { return allocated == 0 ? .online : .mixed }
        if bytes == 0 && allocated == 0 { return .empty }
        return allocated == 0 ? .unknown : .local
    }
}

struct Item: Identifiable, Codable, Hashable {
    let relative: String
    let logical: Int64
    let allocated: Int64
    let dataless: Bool
    let device: Int32
    let inode: UInt64
    let modified: Int64
    let nanos: Int
    var driveID: String? = nil
    var id: String { relative }
    var name: String { relative.split(separator: "/").last.map(String.init) ?? relative }
    var parent: String { String(relative.dropLast(name.count).dropLast()) }
    var storage: Storage { .identify(logical, allocated, dataless) }
    func matchesFile(_ other: Self) -> Bool {
        device == other.device && inode == other.inode && logical == other.logical && modified == other.modified
            && nanos == other.nanos && allocated == other.allocated && dataless == other.dataless
    }
}

struct Folder: Codable, Hashable, Identifiable {
    var name: String
    let dataless: Bool
    var id: String { name }
}

struct Omissions: Codable, Equatable {
    var cloudFolders = 0
    var unavailable = 0
    var links = 0
    var special = 0
    var otherVolumes = 0
    var duplicates = 0
    var limits = 0
    var incomplete: Bool { cloudFolders + unavailable + otherVolumes + limits > 0 }
    var count: Int { cloudFolders + unavailable + links + special + otherVolumes + duplicates + limits }
    var detail: String {
        [
            (cloudFolders, "online folders"), (unavailable, "unreadable"), (links, "links"),
            (special, "special files"), (otherVolumes, "other volumes"),
            (duplicates, "duplicate links"), (limits, "scan limits"),
        ]
        .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
    }
}

struct ResultSet: Codable {
    var files: [Item] = []
    var folders: [Folder] = []
    var omitted = Omissions()
    var directories = 0
    var totalBytes: Int64 = 0
    var totalAllocated: Int64 = 0
    var error: Problem? = nil
    var guarded = false
    var mixedCount: Int { files.filter { $0.storage == .mixed }.count }
    var onlineCount: Int { files.filter { $0.storage == .online }.count }
    mutating func insert(_ file: Item) throws {
        let (size, overflow) = totalBytes.addingReportingOverflow(file.logical)
        let (used, over) = totalAllocated.addingReportingOverflow(file.allocated)
        guard !overflow, !over else { throw Problem.tooLarge }
        totalBytes = size
        totalAllocated = used
        files.append(file)
    }
}

enum Location {
    static let cloud = NSHomeDirectory() + "/Library/CloudStorage"
    static func valid(_ path: String) -> Bool {
        guard path.hasPrefix("/"), path.utf8.count < 4096, !path.utf8.contains(0),
            !path.contains("//"), !path.hasSuffix("/")
        else { return false }
        return !path.split(separator: "/").contains { $0 == "." || $0 == ".." }
    }
    static func allowed(_ path: String) -> Bool {
        guard valid(path) else { return false }
        if path.hasPrefix(cloud + "/GoogleDrive-") { return true }
        // A deliberate local CLI path lets developers test offline, never via links.
        return path.hasPrefix("/private/tmp/") || path.hasPrefix("/private/var/folders/")
    }
    static func parent(_ path: String) -> String {
        guard let i = path.lastIndex(of: "/") else { return "" }
        return String(path[..<i])
    }
    static func leaf(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? "" }
    static func title(_ path: String) -> String {
        let leaf = leaf(path)
        return leaf.hasPrefix("GoogleDrive-") ? String(leaf.dropFirst("GoogleDrive-".count)) : leaf
    }
}

enum Units {
    static func bytes(_ count: Int64) -> String {
        if count < 1024 { return "\(count) B" }
        var value = Double(count)
        var index = 0
        let units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB", "EiB"]
        while value >= 1024 && index < units.count - 1 {
            value /= 1024
            index += 1
        }
        return String(format: value >= 100 ? "%.1f %@" : "%.2f %@", value, units[index])
    }
}
