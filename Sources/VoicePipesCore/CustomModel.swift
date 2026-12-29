import Foundation

/// Imports are content-addressed separately from the signed catalog. Local digests identify
/// subsequent changes, not quality or authenticity. Only fetch known data files, never repo code.
package struct CustomModel: Codable, Identifiable {
    package enum Adapter: String, Codable, CaseIterable { case piper, lapillus }
    package let adapter: Adapter
    package let name: String
    package let hashes: [String]
    package var id: String {
        "custom-" + CatalogModel.digest(Data(([adapter.rawValue] + hashes).joined(separator: "/").utf8)).prefix(20)
    }
    package static var root: URL { CatalogModel.gor.root.deletingLastPathComponent().appendingPathComponent("Custom") }
    package var folder: URL { Self.root.appendingPathComponent(id) }
    package static var installed: [Self] {
        let entries = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return entries.compactMap { url -> Self? in
            guard url.lastPathComponent.hasPrefix("custom-"),
                  let data = try? Data(contentsOf: url.appendingPathComponent("receipt.json")),
                  let item = try? JSONDecoder().decode(Self.self, from: data),
                  item.id == url.lastPathComponent else { return nil }
            return item
        }.sorted { $0.id < $1.id }
    }

    private static func paths(_ adapter: Adapter) -> [String] {
        adapter == .piper ? ["voice.onnx", "voice.onnx.json"] : CatalogModel.lapillus.files.map(\.path)
    }

    package static func checked(_ id: String, adapter: Adapter) throws -> Self {
        guard let item = installed.first(where: { $0.id == id && $0.adapter == adapter }) else {
            throw LocalModelFailure("Custom model missing. See vp models local.")
        }
        let actual = try paths(adapter).map { try hash(item.folder.appendingPathComponent($0)) }
        guard actual == item.hashes else { throw LocalModelFailure("Custom files changed since import. Check the source and reimport.") }
        return item
    }

    private static func hash(_ url: URL) throws -> String {
        CatalogModel.digest(try Data(contentsOf: url, options: .mappedIfSafe))
    }

    /// A local directory or HF repository for Lapillus. A local file or HF blob/resolve URL for Piper.
    package static func install(_ source: String, adapter: Adapter) throws -> Self {
        let fm = FileManager.default
        let stage = root.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: stage) }
        let local = (source as NSString).expandingTildeInPath
        let base: String
        let remote = !local.hasPrefix("/")
        if remote {
            let prefix = "https://huggingface.co/"
            let repo = source.hasPrefix(prefix) ? String(source.dropFirst(prefix.count)) : source
            let parts = repo.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 2, parts.allSatisfy({
                !$0.isEmpty && !$0.hasPrefix(".") && $0.range(of: "[^a-zA-Z0-9_.-]", options: .regularExpression) == nil
            }) else { throw LocalModelFailure("Use a Hugging Face link or an absolute local path.") }
            let root = prefix + parts[0] + "/" + parts[1] + "/resolve/"
            switch adapter {
            case .lapillus:
                guard parts.count == 2 else { throw LocalModelFailure("Use the Lapillus-compatible repository URL.") }
                base = root + "main"
            case .piper:
                guard parts.count >= 5, ["blob", "resolve"].contains(parts[2]) else {
                    throw LocalModelFailure("Paste a link to the .onnx file. Its .onnx.json must be beside it.")
                }
                base = root + parts.dropFirst(3).joined(separator: "/")
            }
        } else { base = local }
        if adapter == .piper && !base.hasSuffix(".onnx") { throw LocalModelFailure("Choose a Piper .onnx file.") }

        let paths = paths(adapter)
        for path in paths {
            let from = adapter == .lapillus ? base + "/" + path : base + (path.hasSuffix(".json") ? ".json" : "")
            let target = stage.appendingPathComponent(path)
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            let limit = path.hasSuffix(".json") || path.hasSuffix(".txt") ? 4_000_000 : 800_000_000
            if remote {
                try CatalogModel.run("/usr/bin/curl", ["-q", "--proto", "=https", "-fsSL", "--max-time", "900",
                    "--max-filesize", String(limit), "-o", target.path, from], failure: "Could not download " + path)
            } else {
                let url = URL(fileURLWithPath: from).resolvingSymlinksInPath()
                let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                guard info.isRegularFile == true, let size = info.fileSize, size <= limit else {
                    throw LocalModelFailure("Expected a regular model file within size limits.")
                }
                try fm.copyItem(at: url, to: target)
            }
        }
        let hashes = try paths.map { try hash(stage.appendingPathComponent($0)) }
        let item = Self(adapter: adapter, name: (base as NSString).lastPathComponent, hashes: hashes)
        if fm.fileExists(atPath: item.folder.path) { return try checked(item.id, adapter: adapter) }
        switch adapter {
        case .piper:
            let data = try Data(contentsOf: stage.appendingPathComponent("voice.onnx.json"))
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            guard (json?["audio"] as? [String: Any])?["sample_rate"] as? Int == 22050 else {
                throw LocalModelFailure("This adapter requires a 22,050 Hz Piper voice.")
            }
            try Gor.provision(stage)
            _ = try Gor.samples("Hello.", folder: stage, filename: "voice.onnx")
        case .lapillus:
            // The current native decoder has fixed tensor offsets. Other weights are fine, other layouts aren't.
            guard hashes[paths.firstIndex(of: "decoder.json")!] == CatalogModel.lapillus.files.first(where: { $0.path == "decoder.json" })?.sha256,
                  try Data(contentsOf: stage.appendingPathComponent("decoder.bin")).count == 20010500 else {
                throw LocalModelFailure("Expected a Lapillus v2 Core ML decoder layout.")
            }
        }
        try JSONEncoder().encode(item).write(to: stage.appendingPathComponent("receipt.json"))
        try fm.moveItem(at: stage, to: item.folder)
        return item
    }
}
