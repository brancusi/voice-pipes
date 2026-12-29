import AVFoundation
import Foundation

/// Install Piper into a private, relocatable environment once. Only hashed Apple silicon wheels.
package enum Gor {
    package static let requirements = """
    flatbuffers==26.12.11 --hash=sha256:d66fbef33012bcb895eed8254f91ced8c3d5ef4ed6019ae3fe96195edd53e6b3
    numpy==2.6.0 --hash=sha256:d1d547b9a856331708e9d722ff6c291d93b79730d27103513b63590e186befeb
    onnxruntime==1.32.0 --hash=sha256:d52510bbbcc880c13b826f7d75cdf33ac5cf0bb864d960000fc29ce73f0cb83e
    packaging==26.4 --hash=sha256:81383611a09c1bc0b08b76e0fd5829d7c6824c65b27a6aee339da133f4233ea2
    pathvalidate==3.3.1 --hash=sha256:5263baab691f8e1af96092fa5137ee17df5bdfbd6cff1fcac4d6ef4bc2e1735f
    piper-tts==1.9.3 --hash=sha256:8b45d4c01c5e1489333de5a980e3083015aac380b6b1025083fb032baa195df3
    protobuf==7.37.1 --hash=sha256:e68478a816f168492354ee05fea56fd114ecf3d19014a9e8bd2afb15ecb82713
    """

    package static func provision(_ folder: URL) throws {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let paths = ["/opt/homebrew/bin/uv", "/usr/local/bin/uv", home + "/.local/bin/uv",
                     home + "/.local/share/mise/installs/uv/latest/uv-aarch64-apple-darwin/uv"]
        guard let uv = paths.first(where: fm.isExecutableFile) else {
            throw LocalModelFailure("Piper needs uv for setup. Install uv (brew install uv), then retry.")
        }
        let lock = folder.appendingPathComponent("requirements.txt")
        try requirements.write(to: lock, atomically: true, encoding: .utf8)
        let failure = "Could not install Piper. Check uv, Python 3.12 and access to PyPI."
        try CatalogModel.run(uv, ["--no-config", "venv", "--python", "3.12", "--relocatable",
                                  folder.appendingPathComponent("runtime").path], failure: failure)
        try CatalogModel.run(uv, ["--no-config", "pip", "install", "--python", python(folder),
                                  "--only-binary", ":all:", "--require-hashes", "-r", lock.path], failure: failure)
        try validate(folder)
    }

    private static func python(_ folder: URL) -> String { folder.appendingPathComponent("runtime/bin/python").path }

    package static func validate(_ folder: URL) throws {
        try CatalogModel.run(python(folder), ["-I", "-c", "from piper_tts import PiperVoice"],
                             failure: "Piper is unavailable. Reinstall the voice.")
    }

    package static func samples(_ text: String, folder: URL = CatalogModel.gor.folder,
                        filename: String = "v3/hy_AM-gor-medium.onnx") throws -> [Float] {
        let wav = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: wav) }
        let failure = "Piper could not read this reply."
        try CatalogModel.run(python(folder), ["-I", "-m", "piper_tts", "-m",
            folder.appendingPathComponent(filename).path, "-f", wav.path],
            input: Data(text.utf8), failure: failure)
        let file = try AVAudioFile(forReading: wav)
        guard file.length > 0, file.processingFormat.sampleRate == 22050,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
        else { throw LocalModelFailure(failure) }
        try file.read(into: buffer)
        guard let channel = buffer.floatChannelData?[0] else { throw LocalModelFailure(failure) }
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }
}
