import Darwin
import Foundation

// This executable has no UI or document-opening APIs. It emits one bounded
// response to its parent's pipe. A failed guard is terminal, including on retry.
@main
enum ScanTool {
    static func main() {
        var response: ResultSet
        do {
            guard dc_guard() == 1 else { throw Problem.guardFailed }
            let args = CommandLine.arguments
            guard args.count == 3, let mode = Mode(rawValue: args[1]) else { throw Problem.invalid }
            let path = args[2]
            guard mode == .accounts ? path == Location.cloud : Location.allowed(path) else { throw Problem.invalid }
            let walker = Walker(mode: mode)
            try walker.start(path)
            guard dc_guard_active() == 1 else { throw Problem.guardFailed }
            response = walker.result
            response.guarded = true
        } catch {
            response = ResultSet(error: error as? Problem ?? .blocked)
        }
        guard let output = try? JSONEncoder().encode(response) else { exit(70) }
        FileHandle.standardOutput.write(output)
    }
}

private struct Key: Hashable {
    let device: Int32
    let inode: UInt64
}

private final class Walker {
    let mode: Mode
    var result = ResultSet()
    private var seen: Set<Key> = []
    private var entries = 0
    private var pathBytes = 0
    private var limited = false
    private let startTime = DispatchTime.now().uptimeNanoseconds

    init(mode: Mode) { self.mode = mode }

    func start(_ requested: String) throws {
        let path = mode == .identity ? Location.parent(requested) : requested
        var fd = dc_root()
        guard fd >= 0 else { throw Problem.guardFailed }
        defer { close(fd) }
        var current = stat()
        for part in path.split(separator: "/") {
            guard dc_guard_active() == 1 else { throw Problem.guardFailed }
            let name = String(part)
            guard dc_stat(fd, name, &current) == 0 else { throw Problem.unavailable }
            guard dc_kind(&current) == 2 else { throw Problem.invalid }
            guard !isPlaceholder(current) else { throw Problem.placeholder }
            let child = dc_child(fd, name, &current)
            guard child >= 0 else { throw Problem.unavailable }
            close(fd)
            fd = child
        }
        if mode == .identity {
            let name = Location.leaf(requested)
            var before = stat()
            guard dc_stat(fd, name, &before) == 0, dc_kind(&before) == 1, before.st_dev == current.st_dev else {
                throw Problem.changed
            }
            var item = try record(name, before)
            var buffer = [CChar](repeating: 0, count: 256)
            let length = dc_drive_id(requested, &buffer, 255)
            if length > 0 && length <= 255 {
                var bytes = buffer.prefix(length).map { UInt8(bitPattern: $0) }
                if bytes.last == 0 { bytes.removeLast() }
                if let value = String(bytes: bytes, encoding: .utf8),
                    !value.isEmpty
                        && value.utf8.allSatisfy({
                            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
                                || $0 == 95
                        })
                {
                    item.driveID = value
                }
            }
            var after = stat()
            guard dc_stat(fd, name, &after) == 0, dc_kind(&after) == 1,
                item.matchesFile(try record(name, after))
            else { throw Problem.changed }
            try result.insert(item)
        } else {
            try walk(fd, current.st_dev, "", depth: 0)
        }
    }

    private func isPlaceholder(_ s: stat) -> Bool { s.st_flags & UInt32(SF_DATALESS) != 0 }
    private func record(_ name: String, _ s: stat) throws -> Item {
        guard s.st_size >= 0, s.st_blocks >= 0, s.st_blocks <= Int64.max / 512 else { throw Problem.tooLarge }
        return Item(
            relative: name, logical: s.st_size, allocated: s.st_blocks * 512,
            dataless: isPlaceholder(s), device: s.st_dev, inode: s.st_ino,
            modified: Int64(s.st_mtimespec.tv_sec), nanos: s.st_mtimespec.tv_nsec)
    }

    private func walk(_ fd: Int32, _ device: Int32, _ prefix: String, depth: Int) throws {
        guard dc_guard_active() == 1 else { throw Problem.guardFailed }
        let copy = dup(fd)
        guard copy >= 0, let directory = fdopendir(copy) else {
            if copy >= 0 { close(copy) }
            if depth == 0 { throw Problem.unavailable }
            result.omitted.unavailable += 1
            return
        }
        defer { closedir(directory) }
        result.directories += 1
        var buffer = [CChar](repeating: 0, count: 1024)
        while !limited {
            let state = dc_next(directory, &buffer, buffer.count)
            if state == 0 { break }
            if state == -1 {
                if depth == 0 { throw Problem.unavailable }
                result.omitted.unavailable += 1
                break
            }
            guard state == 1, let name = String(validatingUTF8: buffer), !name.contains("/") else {
                result.omitted.unavailable += 1
                continue
            }
            if name == "." || name == ".." { continue }
            if mode == .accounts && !name.hasPrefix("GoogleDrive-") { continue }
            entries += 1
            let relative = prefix + name
            pathBytes += relative.utf8.count
            if entries > 120_000 || pathBytes > 24 * 1024 * 1024
                || (entries % 128 == 0 && DispatchTime.now().uptimeNanoseconds - startTime > 45_000_000_000)
            {
                limited = true
                result.omitted.limits += 1
                break
            }
            var info = stat()
            guard dc_stat(fd, name, &info) == 0 else {
                result.omitted.unavailable += 1
                continue
            }
            if info.st_dev != device && mode != .accounts {
                result.omitted.otherVolumes += 1
                continue
            }
            switch dc_kind(&info) {
            case 1:
                guard mode == .scan else { continue }
                if info.st_nlink > 1 && !seen.insert(Key(device: info.st_dev, inode: info.st_ino)).inserted {
                    result.omitted.duplicates += 1
                    continue
                }
                try result.insert(record(relative, info))
            case 2:
                if mode == .accounts || mode == .browse {
                    if !name.hasPrefix(".") {
                        result.folders.append(Folder(name: name, dataless: isPlaceholder(info)))
                    }
                    continue
                }
                guard !isPlaceholder(info) else {
                    result.omitted.cloudFolders += 1
                    continue
                }
                guard depth < 62 && relative.utf8.count < 3600 else {
                    result.omitted.limits += 1
                    continue
                }
                let child = dc_child(fd, name, &info)
                guard child >= 0 else {
                    result.omitted.unavailable += 1
                    continue
                }
                do {
                    defer { close(child) }
                    try walk(child, device, relative + "/", depth: depth + 1)
                }
            case 3: result.omitted.links += 1
            default: result.omitted.special += 1
            }
        }
    }
}
