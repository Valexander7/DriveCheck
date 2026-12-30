import Foundation
import SwiftUI

@main struct Logic {
    static var checks = 0
    static func verify(_ ok: Bool, _ what: String) {
        checks += 1
        if !ok { fatalError(what) }
    }
    @MainActor static func main() async throws {
        verify(Storage.identify(100, 0, true) == .online, "zero local blocks with cloud flag")
        verify(Storage.identify(100, 10, true) == .mixed, "partly cached online file")
        verify(Storage.identify(100, 512, true) == .mixed, "do not assume fully present from size")
        verify(Storage.identify(1000, 0, false) == .unknown, "sparse file is not a cloud item")
        verify(Storage.identify(1000, 512, false) == .local, "compressed local file")
        verify(Storage.identify(0, 0, false) == .empty, "empty file")
        verify(Storage.identify(1, 4096, false) == .local, "rounding")
        verify(Units.bytes(0) == "0 B", "zero bytes")
        verify(Units.bytes(1536) == "1.50 KiB", "binary sizes")
        verify(Units.bytes(5 << 40) == "5.00 TiB", "large size")
        for bad in [
            "/", "x", "/private/tmp/../bad", "/private/tmp//bad", "/private/tmp/./x", "/etc/passwd",
            "/private/tmp/name\0xxx",
        ] {
            verify(!Location.allowed(bad), "block invalid path")
        }
        var a = Item(
            relative: "path/full name.mov", logical: 12, allocated: 0, dataless: true, device: 1, inode: 55,
            modified: 1, nanos: 0)
        verify(a.parent == "path" && a.name == "full name.mov", "split name")
        let sha = String(repeating: "c", count: 64)
        let google = "{\"id\":\"abc\",\"size\":\"12\",\"sha256Checksum\":\"\(sha)\"}"
        func verdict(_ hash: String, _ metadata: String) -> Comparison {
            Comparison.check(file: a, original: hash, drive: metadata)
        }
        verify(verdict(sha, google) == .noID, "no local ID")
        a.driveID = "abc"
        verify(verdict(sha.uppercased(), google) == .matched, "matching")
        verify(
            verdict(sha, google.replacingOccurrences(of: "sha256Checksum", with: "sha256_checksum")) == .matched,
            "Drive connector")
        verify(verdict(String(repeating: "d", count: 64), google) == .different, "mismatch")
        verify(verdict("abc", google) == .invalidSource, "invalid hash")
        verify(verdict(sha, google.replacingOccurrences(of: "abc", with: "xyz")) == .wrongItem, "wrong ID")
        verify(verdict(sha, google.replacingOccurrences(of: "12", with: "13")) == .sizeChanged, "wrong size")
        verify(verdict(sha, "{}") == .noEvidence, "no upload claim without evidence")
        verify(verdict(sha, String(google.dropLast()) + ",\"trashed\":true}") == .noEvidence, "trashed")
        verify(
            verdict(sha, google.replacingOccurrences(of: "sha256Checksum", with: "md5Checksum")) == .noEvidence,
            "wrong algorithm")
        verify(verdict(sha, google.replacingOccurrences(of: sha, with: "🤝")) == .noEvidence, "invalid digest")
        var x = a
        x = Item(
            relative: a.relative, logical: 12, allocated: 4096, dataless: false, device: 1, inode: 55, modified: 1,
            nanos: 0)
        verify(!x.matchesFile(a), "hydrated since scan")
        var report = ResultSet(guarded: true)
        try report.insert(a)
        try report.insert(x)
        verify(report.totalBytes == 24 && report.totalAllocated == 4096, "sums")
        let summary = Summary(report)
        verify(summary.filesUsingSpace == 1 && summary.onlineOnly == 1, "counts")
        var maxed = ResultSet(totalBytes: Int64.max)
        do {
            try maxed.insert(a)
            verify(false, "unsafe overflow")
        } catch Problem.tooLarge { verify(true, "overflow rejected") }
        let testReport = report
        let s = Session(fetch: { request, path in
            if path.hasSuffix("slow") { try? await Task.sleep(nanoseconds: 150_000_000) }
            if path.hasSuffix("gone") { throw Problem.unavailable }
            if path.hasSuffix("guard") { return ResultSet(guarded: false) }
            return testReport
        })
        s.browse("/private/tmp/slow")
        s.stop()
        try await Task.sleep(nanoseconds: 50_000_000)
        verify(!s.isBusy && s.mode == .accounts && s.report.files.isEmpty, "cancel")
        s.browse("/private/tmp/slow")
        s.browse("/private/tmp/fast")
        try await Task.sleep(nanoseconds: 50_000_000)
        verify(s.path.hasSuffix("fast"), "obsolete result dropped")
        s.scan()
        try await Task.sleep(nanoseconds: 50_000_000)
        verify(s.summary?.files == 2 && s.rows.count == 2, "present result")
        s.filter = .online
        verify(s.rows.count == 1 && s.rows.first?.logical == 12, "filter")
        verify(s.visibleBytes == 0 && s.hasFilter, "filtered amount")
        s.mark(a, result: .matched)
        verify(s.comparisons.count == 1, "comparison saved for this snapshot only")
        s.mark(a, result: .different)
        verify(s.comparisons[a.relative] == .different, "bad fingerprint replaces prior result")
        s.browse("/private/tmp/gone")
        try await Task.sleep(nanoseconds: 50_000_000)
        verify(s.fault == .unavailable && s.path.hasSuffix("fast"), "failure preserves old label")
        s.browse("/private/tmp/guard")
        try await Task.sleep(nanoseconds: 50_000_000)
        verify(s.fault == .guardFailed, "fail closed")
        s.entered("/etc")
        verify(s.fault == .invalid, "custom path")
        s.forget()
        verify(s.comparisons.isEmpty && s.rows.isEmpty && s.checkedAt == nil && s.fault == nil, "forget on close")
        let j = RunningJob()
        j.cancel()
        do {
            _ = try Runner.run(.scan, "/private/tmp/cancel", job: j)
            verify(false, "late launch")
        } catch Problem.stopped { verify(true, "stop before launch") }
        print("\(checks) storage, comparison and session checks passed")
    }
}
