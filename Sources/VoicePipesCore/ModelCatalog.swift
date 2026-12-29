import CryptoKit
import Foundation

package struct LocalModelFailure: LocalizedError {
    package let errorDescription: String?
    package init(_ message: String) { errorDescription = message }
}

/// A repository URL selects a reviewed adapter. Never run code or follow file paths from a model card.
package enum CatalogModel: String, CaseIterable {
    case lapillus, gor

    package static func resolve(_ input: String) throws -> Self {
        let name = input.hasSuffix("/") ? String(input.dropLast()) : input
        guard let model = allCases.first(where: {
            name == $0.rawValue || name == $0.repository || name == "https://huggingface.co/" + $0.repository
        }) else { throw LocalModelFailure("Outside the tested catalog. Use vp models install <source> --try piper or --try lapillus for a compatible custom model.") }
        return model
    }

    package var root: URL {
        let fm = FileManager.default
        let base = ProcessInfo.processInfo.environment["VP_MODEL_HOME"].map { URL(fileURLWithPath: $0) }
            ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("VoiceTools/Models")
        return base.appendingPathComponent(rawValue)
    }

    package var folder: URL { root.appendingPathComponent(revision) }
    package var size: Int64 { files.reduce(0) { $0 + $1.bytes } }

    // Available means tested upstream. Verified requires checking every installed byte on this Mac.
    package var status: String {
        guard FileManager.default.fileExists(atPath: folder.path) else { return "Available" }
        do {
            try verifyInstallation()
            return "Verified"
        } catch { return "Verification failed" }
    }

    package func verifyInstallation() throws {
        for file in files {
            try verify(folder.appendingPathComponent(file.path), bytes: file.bytes, digest: file.sha256)
        }
    }

    package static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func verify(_ file: URL, bytes: Int64, digest: String) throws {
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        guard data.count == bytes, Self.digest(data) == digest else {
            throw LocalModelFailure("Verification failed for \(file.lastPathComponent). Move \(folder.path) aside and retry.")
        }
    }

    /// Called off the UI thread. The CLI and app may prepare the same model simultaneously.
    package func install() throws {
        if self == .lapillus {
            guard #available(macOS 15, *) else { throw LocalModelFailure("Lapillus requires macOS 15 or later.") }
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: folder.path) {
            try verifyInstallation()
            if self == .gor { try Gor.validate(folder) }
            return
        }
        let stage = root.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: stage) }
        for file in files {
            let target = stage.appendingPathComponent(file.path)
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            let url = "https://huggingface.co/\(repository)/resolve/\(revision)/\(file.path)"
            try Self.run("/usr/bin/curl", ["-q", "--proto", "=https", "-fsSL", "--retry", "2",
                                            "--connect-timeout", "15", "--max-time", "900",
                                            "--max-filesize", String(max(16384, file.bytes)), "-o", target.path, url],
                         failure: "Could not download \(file.path) from Hugging Face. Check your connection and retry.")
            try verify(target, bytes: file.bytes, digest: file.sha256)
        }
        if self == .gor { try Gor.provision(stage) }
        do { try fm.moveItem(at: stage, to: folder) }
        catch {
            guard fm.fileExists(atPath: folder.path) else { throw error }
            try install()
        }
    }

    package static func run(_ executable: String, _ arguments: [String], input: Data? = nil, failure: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardInput = pipe
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        if let input { try? pipe.fileHandleForWriting.write(contentsOf: input) }
        try? pipe.fileHandleForWriting.close()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw LocalModelFailure(failure) }
    }
}
