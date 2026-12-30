import Foundation

enum Command {
    static func emit<T: Encodable>(_ value: T) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let result = try encoder.encode(value)
        FileHandle.standardOutput.write(result)
        FileHandle.standardOutput.write(Data([10]))
    }

    static func run(_ args: [String]) throws {
        if args == ["--accounts"] {
            try emit(try Runner.run(.accounts, Location.cloud).folders.map(\.name))
            return
        }
        if args == ["--help"] {
            print(
                """
                DriveCheck   Local Google Drive metadata only
                --accounts           Print account directory names (private).
                --scan FOLDER        Print counts, sizes and omissions only.
                --inventory FOLDER   Include file names, timestamps and storage flags (private).
                --browse FOLDER      List immediate visible folders, without entering them.
                --identity FILE      Read Drive’s item ID and storage metadata (private).
                --verify FILE        Read {"original":"…","drive":{"id":"…","size":"…","sha256Checksum":"…"}} on stdin.
                Use an absolute Google Drive folder in ~/Library/CloudStorage, without symlinks.
                The verifier compares a supplied SHA-256 with a Drive metadata record. It never opens a file.
                Incomplete scan summaries have incomplete=true. No result authorizes deletion.
                """)
            return
        }
        guard args.count == 2 else { throw Problem.invalid }
        let path = args[1]
        switch args[0] {
        case "--scan": try emit(Summary(try Runner.run(.scan, path)))
        case "--inventory": try emit(try Runner.run(.scan, path))
        case "--browse": try emit(try Runner.run(.browse, path))
        case "--identity", "--verify":
            guard let item = try Runner.run(.identity, path).files.first else { throw Problem.unavailable }
            if args[0] == "--identity" {
                try emit(item)
                return
            }
            // Reject redirected regular files. Only piped, bounded metadata is accepted.
            var source = stat()
            guard fstat(STDIN_FILENO, &source) == 0, (source.st_mode & S_IFMT) == S_IFIFO else {
                throw Problem.malformed
            }
            var input = Data()
            while input.count <= 65536 {
                let part = FileHandle.standardInput.readData(ofLength: 65537 - input.count)
                if part.isEmpty { break }
                input.append(part)
            }
            guard input.count <= 65536,
                let json = try JSONSerialization.jsonObject(with: input) as? [String: Any],
                let original = json["original"] as? String, let drive = json["drive"] as? [String: Any],
                let metadata = String(data: try JSONSerialization.data(withJSONObject: drive), encoding: .utf8)
            else { throw Problem.malformed }
            let judgement = Comparison.check(file: item, original: original, drive: metadata)
            try emit(["comparison": judgement.rawValue, "meaning": judgement.detail])
            if judgement != .matched { exit(2) }
        default: throw Problem.invalid
        }
    }
}
