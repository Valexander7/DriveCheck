import AppKit
import SwiftUI

// Test entry points never show a window or create a status item. Preview uses
// invented examples only, even on a machine with Google Drive installed.
@MainActor enum Preview {
    static func sample() throws -> ResultSet {
        let gib: Int64 = 1 << 30
        var report = ResultSet(directories: 4, guarded: true)
        let examples: [(String, Int64, Int64, Bool)] = [
            ("Camera A/Opening take.mov", 15 * gib, 11 * gib, true),
            ("Program/Workshop recording.mkv", 8 * gib, 8 * gib, false),
            ("Audio/Room microphone.wav", gib / 2, gib / 2, false),
            ("Slides/Presentation.key", 34 * 1024 * 1024, 34 * 1024 * 1024, false),
            ("Camera B/Questions & answers, second camera.mov", 22 * gib, 0, true),
            ("Camera A/Closing take.mov", 13 * gib, 0, true),
            ("Graphics/Lower thirds.zip", 2 * gib, 0, true),
            ("Mix/Backup audio.wav", gib, 0, true),
        ]
        for (i, ex) in examples.enumerated() {
            try report.insert(
                Item(
                    relative: ex.0, logical: ex.1, allocated: ex.2, dataless: ex.3, device: 1, inode: UInt64(i),
                    modified: 0, nanos: 0, driveID: "sample123"))
        }
        return report
    }

    // Exercise the same navigation and lifetime as a real window with no
    // screenshots or file paths in the output. The caller chooses a mounted folder.
    private static func live(_ path: String, front: pid_t?) throws {
        let prefix = Location.cloud + "/GoogleDrive-"
        guard path.hasPrefix(prefix), Location.valid(path) else { throw Problem.invalid }
        let s = Session()
        let w = CheckWindow(
            contentRect: .init(x: 0, y: 0, width: 656, height: 574),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.isRestorable = false
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: DriveView(s: s, allowSheets: false))
        func settle() throws {
            let deadline = Date().addingTimeInterval(75)
            repeat {
                RunLoop.current.run(until: Date().addingTimeInterval(0.025))
            } while s.busy != nil && Date() < deadline
            if let problem = s.fault { throw problem }
            w.contentView?.layoutSubtreeIfNeeded()
            guard s.busy == nil && !w.isVisible && NSApp.activationPolicy() == .prohibited else {
                throw Problem.blocked
            }
        }
        s.accounts()
        try settle()
        let component = String(path.dropFirst(Location.cloud.count + 1).prefix(while: { $0 != "/" }))
        guard s.report.folders.contains(where: { $0.name == component }) else { throw Problem.unavailable }
        s.entered(path)
        try settle()
        guard s.path == path, s.mode == .browse else { throw Problem.invalid }
        s.scan()
        try settle()
        guard let first = s.rows.first, let counts = s.summary, counts.guardEnabled,
            s.mode == .report, s.rows.count == counts.files
        else { throw Problem.unavailable }
        s.filter = .mixed
        guard s.visibleBytes == counts.mixedAllocatedBytes && s.rows.count == counts.partlyStored else {
            throw Problem.malformed
        }
        s.filter = .all
        s.details(first)
        try settle()
        guard let item = s.selected, item.matchesFile(first) else { throw Problem.changed }
        s.selected = nil
        s.up()
        try settle()
        guard s.mode == .browse && s.rows.isEmpty else { throw Problem.malformed }
        s.scan()
        s.stop()
        try settle()
        guard s.mode == .browse && s.rows.isEmpty else { throw Problem.malformed }
        s.forget()
        guard
            s.mode == .accounts && s.selected == nil && s.report.files.isEmpty
                && NSWorkspace.shared.frontmostApplication?.processIdentifier == front
        else { throw Problem.blocked }
        try Command.emit(counts)
    }

    static func run(_ args: [String]) throws {
        guard NSApp.activationPolicy() == .prohibited else { throw Problem.blocked }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if args.first == "--ui-check" && args.count == 2 {
            try live(args[1], front: front)
            return
        }
        let session = Session()
        let root = Location.cloud + "/GoogleDrive-example/My Drive"
        var r = try sample()
        let compact = args.contains("small")
        if args.contains("partial") {
            r.omitted.cloudFolders = 2
            r.files.append(
                Item(
                    relative: String(repeating: "Long folder/", count: 8)
                        + String(repeating: "新しいメディア 🎙 ", count: 8) + ".mov",
                    logical: 0, allocated: 0, dataless: false, device: 1, inode: 88, modified: 0, nanos: 0))
        }
        session.present(r, at: root + "/Workshop recordings", mode: .report)
        if args.contains("empty") {
            session.filter = .online
            session.search = "missing"
        }
        if args.contains("accounts") {
            session.present(
                ResultSet(folders: [
                    Folder(name: "GoogleDrive-personal@example.com", dataless: false),
                    Folder(name: "GoogleDrive-media@example.com", dataless: false),
                ]), at: Location.cloud, mode: .accounts)
        }
        if args.contains("browse") {
            session.present(
                ResultSet(folders: [
                    Folder(name: "Events", dataless: false), Folder(name: "Media archive", dataless: true),
                ]), at: root, mode: .browse)
        }
        if args.contains("failed") { session.fault = .blocked }
        // Public examples contain no clock, account records or live usage.
        session.checkedAt = nil
        let size = compact ? CGSize(width: 592, height: 460) : CGSize(width: 656, height: 574)
        let dark = args.contains("dark")
        let colors: ColorScheme = dark ? .dark : .light
        let subject: AnyView
        if args.contains("details") {
            subject = AnyView(DetailView(item: r.files[0], onCompared: { _ in }, comparing: true))
        } else {
            subject = AnyView(DriveView(s: session))
        }
        let v = NSHostingView(
            rootView: subject.frame(width: size.width, height: size.height).background(
                Color(nsColor: .windowBackgroundColor)
            ).environment(\.colorScheme, colors))
        v.frame = .init(origin: .zero, size: size)
        v.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let win = NSWindow(contentRect: v.frame, styleMask: .borderless, backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.contentView = v
        win.appearance = v.appearance
        v.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.09))
        v.layoutSubtreeIfNeeded()
        guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { throw Problem.blocked }
        v.cacheDisplay(in: v.bounds, to: rep)
        guard !win.isVisible, NSWorkspace.shared.frontmostApplication?.processIdentifier == front else {
            throw Problem.blocked
        }
        if args.first == "--ui-check" {
            guard session.rows.count == 8 else { throw Problem.malformed }
            session.filter = .mixed
            guard session.rows.count == 1 else { throw Problem.malformed }
            session.filter = .stored
            guard session.rows.count == 4 else { throw Problem.malformed }
            session.search = "microphone"
            guard session.rows.count == 1 else { throw Problem.malformed }
            session.forget()
            guard session.rows.isEmpty, session.report.files.isEmpty, session.checkedAt == nil else {
                throw Problem.malformed
            }
            print("Offscreen interface and filtering passed. Focus unchanged.")
        } else {
            let png = try publicPreview(rep)
            FileHandle.standardOutput.write(png)
        }
    }

    // AppKit's default output can identify the display through its ICC profile.
    // Render into sRGB and retain only the chunks that encode the RGBA pixels.
    private static func publicPreview(_ image: NSBitmapImageRep) throws -> Data {
        guard let pixels = image.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB),
            let canvas = CGContext(
                data: nil, width: pixels.width, height: pixels.height,
                bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Problem.blocked }
        canvas.draw(pixels, in: CGRect(x: 0, y: 0, width: pixels.width, height: pixels.height))
        guard let output = canvas.makeImage(),
            let png = NSBitmapImageRep(cgImage: output).representation(using: .png, properties: [:]),
            png.count >= 8
        else { throw Problem.blocked }
        var cleaned = Data(png.prefix(8))
        var offset = 8
        while offset + 12 <= png.count {
            let count = png[offset..<(offset + 4)].reduce(0) { $0 * 256 + Int($1) }
            let end = offset + count + 12
            guard end <= png.count else { throw Problem.blocked }
            let type = String(decoding: png[(offset + 4)..<(offset + 8)], as: UTF8.self)
            if ["IHDR", "IDAT", "IEND"].contains(type) { cleaned.append(png[offset..<end]) }
            if type == "IEND" { return cleaned }
            offset = end
        }
        throw Problem.blocked
    }
}
