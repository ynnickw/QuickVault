import Foundation
import Security
import Darwin

public protocol CommandRunning: Sendable {
    var isInstalled: Bool { get }
    func run(_ arguments: [String], maximumBytes: Int) async throws -> Data
}

/// Execute only a vendor-signed binary at a standard install path, without a shell.
/// The caller never receives stderr; stdout is bounded and passed directly to the decoder.
public struct SignedCommandRunner: CommandRunning {
    private let paths: [String]
    private let requirement: String
    private let extraEnvironment: [String: String]
    private let timeout: TimeInterval

    public init(paths: [String], requirement: String,
                extraEnvironment: [String: String] = [:], timeout: TimeInterval = 120) {
        self.paths = paths; self.requirement = requirement
        self.extraEnvironment = extraEnvironment; self.timeout = timeout
    }

    private var executable: URL? {
        paths.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath() }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
    public var isInstalled: Bool { executable != nil }

    public static func verifiesSignature(at url: URL, requirement source: String) -> Bool {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(url as CFURL, SecCSFlags(), &code) == errSecSuccess,
              let code,
              SecRequirementCreateWithString(source as CFString, SecCSFlags(), &requirement) == errSecSuccess,
              let requirement else { return false }
        return SecStaticCodeCheckValidity(code, SecCSFlags(), requirement) == errSecSuccess
    }

    public func run(_ arguments: [String], maximumBytes: Int) async throws -> Data {
        try Task.checkCancellation()
        guard let executable else { throw ProviderError.notInstalled }
        guard Self.verifiesSignature(at: executable, requirement: requirement) else {
            throw ProviderError.untrustedBinary
        }
        // Deliberately do not inherit service-account tokens, session tokens, debug
        // flags, custom endpoints, or arbitrary executable paths from the environment.
        var environment = [
            "HOME": NSHomeDirectory(), "USER": NSUserName(), "LOGNAME": NSUserName(),
            "PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin", "LANG": "en_US.UTF-8"
        ]
        environment.merge(extraEnvironment) { _, new in new }
        let job = ProcessJob()
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        continuation.resume(returning: try job.execute(executable: executable, arguments: arguments,
                            environment: environment, timeout: timeout, maximumBytes: maximumBytes))
                    } catch { continuation.resume(throwing: error) }
                }
            }
        }, onCancel: { job.stop(.cancelled) })
    }
}

private final class ProcessJob: @unchecked Sendable {
    enum StopReason { case cancelled, timedOut, oversized }
    private let lock = NSLock()
    private var process: Process?
    private var reason: StopReason?

    func stop(_ reason: StopReason) {
        lock.lock()
        if self.reason == nil { self.reason = reason }
        let running = process
        lock.unlock()
        if let running, running.isRunning {
            running.terminate()
            // Do not wait indefinitely for a subprocess that ignores SIGTERM.
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
                if running.isRunning { Darwin.kill(running.processIdentifier, SIGKILL) }
            }
        }
    }

    func execute(executable: URL, arguments: [String], environment: [String: String],
                 timeout: TimeInterval, maximumBytes: Int) throws -> Data {
        let child = Process()
        child.executableURL = executable
        child.arguments = arguments
        child.environment = environment
        child.standardInput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        child.standardOutput = pipe

        lock.lock()
        if reason != nil { lock.unlock(); throw CancellationError() }
        do { try child.run(); process = child; lock.unlock() }
        catch { lock.unlock(); throw ProviderError.commandFailed }
        let deadline = DispatchWorkItem { [weak self] in self?.stop(.timedOut) }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
        defer {
            deadline.cancel()
            try? pipe.fileHandleForReading.close()
            lock.lock(); process = nil; lock.unlock()
        }

        var output = Data()
        while let bytes = try? pipe.fileHandleForReading.read(upToCount: 16_384), !bytes.isEmpty {
            if output.count + bytes.count > maximumBytes {
                stop(.oversized)
                break
            }
            output.append(bytes)
        }
        child.waitUntilExit()
        lock.lock()
        let stopped = reason
        lock.unlock()
        switch stopped {
        case .cancelled: throw CancellationError()
        case .timedOut: throw ProviderError.timedOut
        case .oversized: throw ProviderError.outputTooLarge
        case nil: break
        }
        guard child.terminationReason == .exit, child.terminationStatus == 0 else {
            throw ProviderError.commandFailed
        }
        return output
    }
}
