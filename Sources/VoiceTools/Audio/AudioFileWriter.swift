import VoicePipesCore
@preconcurrency import AVFoundation
import Foundation

/// Writes a mono recording to WAV, FLAC, M4A or MP3 (the Save audio block). macOS encodes the first three; MP3 goes
/// through LAME or ffmpeg when one is installed, since macOS has no MP3 encoder.
enum AudioFileWriter {
    static func write(_ samples: [Float], sampleRate: Double, format: AudioFileFormat, to url: URL) throws {
        switch format {
        case .wav:
            try writeNative(samples, sampleRate: sampleRate, to: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 24,
                AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            ])
        case .flac:
            try writeNative(samples, sampleRate: sampleRate, to: url, settings: [AVFormatIDKey: kAudioFormatFLAC, AVEncoderBitDepthHintKey: 24])
        case .m4a:
            // AAC tops out at 48 kHz (a faster mic is resampled), and at low rates takes only lower bit rates.
            let rate = min(sampleRate, 48_000)
            try writeNative(rate == sampleRate ? samples : resample(samples, from: sampleRate, to: rate), sampleRate: rate, to: url,
                            settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVEncoderBitRateKey: min(128_000, Int(rate * 8 / 3))])
        case .mp3:
            try writeMP3(samples, sampleRate: sampleRate, to: url)
        }
    }

    /// The MP3 encoder this Mac has: LAME, else ffmpeg (Homebrew's or the system's), else nil.
    static var mp3Encoder: URL? {
        for dir in ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin", "/usr/bin"] {
            for name in ["lame", "ffmpeg"] {
                let url = URL(fileURLWithPath: dir).appendingPathComponent(name)
                if FileManager.default.isExecutableFile(atPath: url.path) { return url }
            }
        }
        return nil
    }

    private static func writeNative(_ samples: [Float], sampleRate: Double, to url: URL, settings: [String: Any]) throws {
        var settings = settings
        settings[AVSampleRateKey] = sampleRate
        settings[AVNumberOfChannelsKey] = 1
        try? FileManager.default.removeItem(at: url)
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { throw AudioFileError.format }
        let chunk = 1 << 16
        var at = 0
        while at < samples.count {
            let count = min(chunk, samples.count - at)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else { break }
            buffer.frameLength = AVAudioFrameCount(count)
            samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress! + at, count: count) }
            try file.write(from: buffer)
            at += count
        }
    }

    private static func resample(_ samples: [Float], from: Double, to: Double) throws -> [Float] {
        guard let inFormat = AVAudioFormat(standardFormatWithSampleRate: from, channels: 1),
              let outFormat = AVAudioFormat(standardFormatWithSampleRate: to, channels: 1),
              let converter = AVAudioConverter(from: inFormat, to: outFormat),
              let input = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: AVAudioFrameCount(samples.count)),
              let output = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: AVAudioFrameCount(Double(samples.count) * to / from) + 1024)
        else { throw AudioFileError.format }
        input.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { input.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        var consumed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if consumed { status.pointee = .endOfStream; return nil }
            consumed = true
            status.pointee = .haveData
            return input
        }
        if let error { throw error }
        return Array(UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength)))
    }

    /// 16-bit WAV to a temporary file, then LAME (VBR ~190 kbps, `-V 2`) or ffmpeg's libmp3lame at the same quality.
    private static func writeMP3(_ samples: [Float], sampleRate: Double, to url: URL) throws {
        guard let encoder = mp3Encoder else { throw AudioFileError.noMP3Encoder }
        let wav = FileManager.default.temporaryDirectory.appendingPathComponent("voice-pipes-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: wav) }
        try writeNative(samples, sampleRate: sampleRate, to: wav, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        ])
        try? FileManager.default.removeItem(at: url)
        let process = Process()
        process.executableURL = encoder
        process.arguments = encoder.lastPathComponent == "lame"
            ? ["--quiet", "-V", "2", wav.path, url.path]
            : ["-hide_banner", "-loglevel", "error", "-y", "-i", wav.path, "-codec:a", "libmp3lame", "-q:a", "2", url.path]
        let errors = Pipe()
        process.standardError = errors
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: url.path) else {
            let message = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw AudioFileError.encoder(encoder.lastPathComponent, message)
        }
    }
}

enum AudioFileError: LocalizedError {
    case format
    case noMP3Encoder
    case encoder(String, String)

    var errorDescription: String? {
        switch self {
        case .format: "Couldn't prepare the audio for writing."
        case .noMP3Encoder: "MP3 needs LAME or ffmpeg, which macOS doesn't include (brew install lame). Or choose M4A: as small, and plays everywhere."
        case .encoder(let name, let message): "\(name) couldn't write the MP3\(message.isEmpty ? "." : ": \(message)")"
        }
    }
}
