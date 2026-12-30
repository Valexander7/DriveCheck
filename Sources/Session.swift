import SwiftUI

enum ViewMode: Equatable { case accounts, browse, report }
enum FileFilter: String, CaseIterable {
    case all = "All files"
    case stored = "Using space"
    case mixed = "Online + local"
    case online = "Online only"
    func includes(_ item: Item) -> Bool {
        switch self {
        case .all: return true
        case .stored: return item.allocated > 0
        case .mixed: return item.storage == .mixed
        case .online: return item.storage == .online
        }
    }
}

@MainActor final class Session: ObservableObject {
    typealias Fetch = @Sendable (Mode, String) async throws -> ResultSet
    @Published var mode = ViewMode.accounts
    @Published var path = Location.cloud
    @Published var report = ResultSet()
    @Published var busy: Mode?
    @Published var fault: Problem?
    @Published var filter: FileFilter = .all { didSet { filterRows() } }
    @Published var search = "" { didSet { filterRows() } }
    @Published var rows: [Item] = []
    @Published var selected: Item?
    @Published var visibleBytes: Int64 = 0
    @Published var comparisons: [String: Comparison] = [:]
    var hasFilter: Bool { filter != .all || !search.isEmpty }
    var footerNote: String {
        if hasFilter { return "\(rows.count.formatted()) shown · \(Units.bytes(visibleBytes)) on this Mac" }
        if !comparisons.isEmpty {
            let matches = comparisons.values.filter { $0 == .matched }.count
            return
                "\(matches) matched · \(comparisons.count - matches) differ · \(report.files.count - comparisons.count) unchecked"
        }
        return "Select a file to check its upload"
    }
    func mark(_ item: Item, result: Comparison) {
        if result.shouldMarkRow { comparisons[item.relative] = result }
    }
    @Published var showPath = false
    @Published var checkedAt: Date?
    @Published var summary: Summary?
    private var ticket = UUID()
    private var work: Task<Void, Never>?
    private let fetch: Fetch
    var isBusy: Bool { busy != nil }
    var hasSelection: Bool { mode != .accounts }
    var isRoot: Bool { Location.parent(path) == Location.cloud }

    init(fetch: @escaping Fetch = { try await Runner.request($0, $1) }) { self.fetch = fetch }
    func accounts() { load(.accounts, Location.cloud) }
    func browse(_ target: String) { load(.browse, target) }
    func scan() { load(.scan, path) }
    func details(_ row: Item) { load(.identity, path + "/" + row.relative, comparing: row) }
    func up() {
        if mode == .report {
            browse(path)
        } else if isRoot {
            accounts()
        } else if mode == .browse {
            browse(Location.parent(path))
        }
    }
    func refresh() {
        switch mode {
        case .accounts: accounts()
        case .browse: browse(path)
        case .report: scan()
        }
    }
    func entered(_ source: String) {
        var candidate = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if candidate.hasPrefix("~/") { candidate = NSHomeDirectory() + String(candidate.dropFirst()) }
        while candidate.hasSuffix("/") { candidate.removeLast() }
        guard candidate.hasPrefix(Location.cloud + "/GoogleDrive-"), Location.valid(candidate) else {
            fault = .invalid
            return
        }
        browse(candidate)
    }
    func stop() {
        ticket = UUID()
        work?.cancel()
        work = nil
        busy = nil
    }
    func forget() {
        stop()
        comparisons.removeAll()
        mode = .accounts
        path = Location.cloud
        report = ResultSet()
        rows = []
        summary = nil
        fault = nil
        selected = nil
        search = ""
        filter = .all
        checkedAt = nil
        showPath = false
    }
    func present(_ result: ResultSet, at path: String, mode: ViewMode) {
        self.path = path
        self.mode = mode
        self.report = result
        comparisons.removeAll()
        if mode == .report {
            summary = Summary(result)
            checkedAt = Date()
        } else {
            summary = nil
            checkedAt = nil
        }
        search = ""
        filter = .all
        fault = nil
    }
    func filterRows() {
        guard mode == .report else {
            rows = []
            visibleBytes = 0
            return
        }
        if !hasFilter {
            rows = report.files
            visibleBytes = report.totalAllocated
            return
        }
        rows = report.files.filter {
            filter.includes($0) && (search.isEmpty || $0.relative.localizedCaseInsensitiveContains(search))
        }
        visibleBytes = rows.reduce(Int64(0)) { $0 + $1.allocated }
    }
    private func load(_ request: Mode, _ target: String, comparing: Item? = nil) {
        stop()
        let token = ticket
        fault = nil
        busy = request
        let query = fetch
        work = Task { [weak self] in
            do {
                let next = try await query(request, target)
                guard let self, token == self.ticket, !Task.isCancelled else { return }
                guard next.guarded else { throw Problem.guardFailed }
                if let comparing {
                    guard var live = next.files.first, live.matchesFile(comparing) else { throw Problem.changed }
                    live = comparing
                    live.driveID = next.files.first?.driveID
                    self.selected = live
                } else {
                    self.present(
                        next, at: target,
                        mode: request == .scan ? .report : (request == .browse ? .browse : .accounts))
                }
                self.busy = nil
                self.work = nil
            } catch {
                guard let self, token == self.ticket, !Task.isCancelled else { return }
                self.busy = nil
                self.work = nil
                self.fault = error as? Problem ?? .blocked
            }
        }
    }
}
