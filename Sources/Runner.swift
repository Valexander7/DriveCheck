import Foundation

// File operations stay in a worker with a separate process policy. Never
// substitute an unprotected process if the sandbox utility is unavailable.
enum Runner {
    static func request(_ mode: Mode, _ path: String) async throws -> ResultSet {
        let active = RunningJob()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            let value = try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<ResultSet, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(with: Result { try run(mode, path, job: active) })
                }
            }
            try Task.checkCancellation()
            return value
        } onCancel: {
            active.cancel()
        }
    }

    static func run(_ mode: Mode, _ path: String, job: RunningJob = .init()) throws -> ResultSet {
        guard mode == .accounts ? path == Location.cloud : Location.allowed(path) else { throw Problem.invalid }
        let package = Bundle.main.bundleURL.appendingPathComponent("Contents")
        let worker = package.appendingPathComponent("Helpers/DriveCheckScan").path
        let policy = package.appendingPathComponent("Resources/Metadata.sb").path
        let target = mode == .identity ? Location.parent(path) : path
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
        process.arguments = [
            "-D", "ROOT=" + target, "-D", "CLOUD=" + Location.cloud, "-f", policy, worker, mode.rawValue, path,
        ]
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        process.environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "LANG": "en_US.UTF-8"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try job.begin(process)
        defer { job.finished() }
        let timeout = DispatchWorkItem { job.cancel() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 70, execute: timeout)
        defer { timeout.cancel() }
        let response = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        if job.cancelled { throw Problem.stopped }
        guard process.terminationStatus == 0, !response.isEmpty,
            var result = try? JSONDecoder().decode(ResultSet.self, from: response)
        else { throw Problem.blocked }
        if let problem = result.error { throw problem }
        guard result.guarded else { throw Problem.guardFailed }
        result.folders.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        result.files.sort {
            if $0.allocated != $1.allocated { return $0.allocated > $1.allocated }
            if $0.logical != $1.logical { return $0.logical > $1.logical }
            return $0.relative < $1.relative
        }
        return result
    }
}

final class RunningJob: @unchecked Sendable {
    private let lock = NSLock()
    private var child: Process?
    private var stopped = false
    var cancelled: Bool { lock.withLock { stopped } }
    func begin(_ process: Process) throws {
        try lock.withLock {
            guard !stopped else { throw Problem.stopped }
            do { try process.run() } catch { throw Problem.blocked }
            child = process
        }
    }
    func cancel() {
        lock.withLock {
            stopped = true
            if let child, child.isRunning { child.terminate() }
        }
    }
    func finished() { lock.withLock { child = nil } }
}
