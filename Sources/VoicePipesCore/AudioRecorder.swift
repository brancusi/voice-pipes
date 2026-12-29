@preconcurrency import AVFoundation
import CoreAudio

/// Whether the microphone stays open between takes ([settings] microphone). Starting a mic takes 150–550 ms
/// (the Studio Display's ~430 ms is the slow one), and the first word was lost in that gap. An open mic starts a take
/// at once and keeps the half second before the press. macOS shows its orange mic dot while it's open.
package enum MicReadiness: String, CaseIterable, Identifiable, Sendable {
    /// Open from launch.
    case always
    /// Open for a few minutes after each take; the first take after a quiet spell starts cold.
    case afterUse = "after-use"
    /// Opened for each take, as before 1.8.3.
    case off

    /// How long `afterUse` keeps it open.
    package static let afterUseSeconds: TimeInterval = 300

    package var id: String { rawValue }

    package var label: String {
        switch self {
        case .always: "Always"
        case .afterUse: "After use"
        case .off: "Off"
        }
    }

    package var detail: String {
        switch self {
        case .always: "The microphone stays open for an instant start. A short buffer in memory lets each take include the half second before you pressed. macOS shows its orange microphone indicator while the mic is open."
        case .afterUse: "The microphone stays open for 5 minutes after each take, so the next one starts instantly. The first take after a quiet spell can miss its first half second."
        case .off: "The microphone opens when you press. Depending on the mic, the first 0.15–0.5 s can be cut off."
        }
    }
}

/// The Mac's microphones, by name (what config.toml and the pickers use; names survive reconnects and read well).
package enum AudioInputs {
    /// `input = "system"`: whatever macOS has as its input (System Settings → Sound), following it when it changes.
    package static let system = "system"

    package struct Device: Hashable {
        package let id: AudioDeviceID
        package let name: String
        package let bluetooth: Bool
    }

    /// Recorders and input pickers both follow hot-plugging and changes in Sound settings.
    package final class Observer {
        private static let addresses = [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice].map {
            AudioObjectPropertyAddress(mSelector: $0, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        }
        private let listener: AudioObjectPropertyListenerBlock

        package init(_ changed: @escaping () -> Void) {
            listener = { _, _ in changed() }
            for var address in Self.addresses {
                AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
            }
        }

        deinit {
            for var address in Self.addresses {
                AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
            }
        }
    }

    /// Every device that can record, in the order macOS lists them.
    package static func all() -> [Device] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            guard hasInput(id), let name = name(id) else { return nil }
            return Device(id: id, name: name, bluetooth: isBluetooth(id))
        }
    }

    /// The device a setting means now: a named mic if it's connected, otherwise the system's input.
    package static func resolve(_ input: String) -> Device? {
        if input != system, let device = all().first(where: { $0.name == input }) { return device }
        return systemDevice()
    }

    /// Is a named mic connected? (`system` always is.)
    package static func isConnected(_ input: String) -> Bool { input == system || all().contains { $0.name == input } }

    package static func systemDevice() -> Device? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr, id != 0,
              let name = name(id) else { return nil }
        return Device(id: id, name: name, bluetooth: isBluetooth(id))
    }

    /// "System (MacBook Pro Microphone)", or the mic's own name.
    package static func label(_ input: String) -> String {
        guard input == system else { return isConnected(input) ? input : "\(input) (not connected)" }
        return systemDevice().map { "System (\($0.name))" } ?? "System"
    }

    private static func hasInput(_ id: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeInput,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func name(_ id: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr, let value = name?.takeRetainedValue() else { return nil }
        return value as String
    }

    private static func isBluetooth(_ id: AudioDeviceID) -> Bool {
        var transport = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &transport) == noErr else { return false }
        return transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
    }
}

/// Captures a microphone (`input`: the system's, or one by name) as 16 kHz mono Float32, the format Parakeet and the
/// cloud STT want. Between takes it can keep the microphone open (`readiness`), holding the last half second for the
/// next take.
package final class AudioRecorder: @unchecked Sendable {
    package static let sampleRate: Double = 16_000
    /// Audio from before the press that an open microphone adds to a take: you tend to start talking as you press.
    package static let prerollSeconds = 0.5

    /// The open microphone (nil when closed).
    private var mic: HALInput?
    /// Guards `samples`, `preroll`, `capturing` and `lastBuffer` (the audio thread writes them), and keeps `onSamples`
    /// in order.
    private let lock = NSLock()
    private var samples: [Float] = []
    private var preroll: [Float] = []
    /// The same take at the microphone's own rate, the channel with sound untouched (for the Save audio block), and the
    /// preroll to go with it. `nil` once the rate changes mid-take (a device switch): then only the 16 kHz copy is whole.
    private var original: [Float]? = []
    /// Whether this take keeps `original` (only a track that saves its audio needs it).
    private var keepingOriginal = false
    private var originalPreroll: [Float] = []
    private var originalRate: Double = 0
    private var capturing = false
    /// When the microphone last delivered audio, and last delivered sound rather than digital silence (system uptime).
    private var lastBuffer: TimeInterval = 0
    private var lastSound: TimeInterval = 0
    /// Whether this take's `onLive` has been sent.
    private var liveSent = false
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate,
                                             channels: 1, interleaved: false)!
    // Main thread only.
    private var running = false
    private var coolDown: DispatchWorkItem?
    /// The device the engine records from, and the check that it still delivers audio.
    private var openDevice: AudioDeviceID?
    /// Reports the actual input of the current take, including any mid-take switches. Main thread only.
    private var onDevice: ((String?) -> Void)?
    private var watchdog: Timer?
    /// Reopens in a row that didn't bring audio back; the watchdog gives up after a few (a device that's gone dead).
    private var silentReopens = 0
    private var deviceObserver: AudioInputs.Observer?
    /// A running engine that's this long without audio has lost its device.
    private static let silentLimit: TimeInterval = 0.75

    /// Called on the audio thread with each converted block of a take (the preroll first, on the caller's thread).
    package var onSamples: (@Sendable ([Float]) -> Void)?
    /// Normalized input level (0...1) for the HUD meter.
    package var onLevel: (@Sendable (Float) -> Void)?
    /// If start() didn't report a live mic, called once when it first hears sound.
    /// A Bluetooth headset sends ~0.5 s of digital silence while it switches to call mode
    /// (~0.8 s from the press for AirPods), and anything said before this is lost.
    package var onLive: (@Sendable () -> Void)?

    /// What happens between takes. Off for recorders other than the app's own; set on the main thread.
    package var readiness: MicReadiness = .off {
        didSet { if readiness != oldValue { settle() } }
    }

    /// `AudioInputs.system` or a mic's name. A named mic that isn't connected records from the system's input.
    package let input: String

    package init(input: String = AudioInputs.system) {
        self.input = input
        deviceObserver = AudioInputs.Observer { [weak self] in self?.devicesChanged() }
    }

    deinit { watchdog?.invalidate() }

    /// Returns true if the mic was already hearing when pressed. `keepOriginal` also keeps the take
    /// at the microphone's own rate for `takeOriginal()`.
    @discardableResult
    package func start(keepOriginal: Bool = false, onDevice: ((String?) -> Void)? = nil) throws -> Bool {
        coolDown?.cancel()
        coolDown = nil
        // An open microphone that's gone quiet (its device changed without telling the engine) is reopened, so this
        // take records. A live one delivers a buffer every ~20 ms.
        if running, lock.withLock({ ProcessInfo.processInfo.systemUptime - lastBuffer }) > Self.silentLimit { stopEngine() }
        let wasOpen = running
        if !running { try startEngine() }
        let live = lock.withLock {
            let keep = Int(Self.sampleRate * Self.prerollSeconds)
            samples = Array(preroll.suffix(keep))
            preroll.removeAll(keepingCapacity: true)
            keepingOriginal = keepOriginal
            original = keepOriginal ? Array(originalPreroll.suffix(Int(originalRate * Self.prerollSeconds))) : []
            originalPreroll.removeAll(keepingCapacity: true)
            capturing = true
            if !samples.isEmpty { onSamples?(samples) }
            liveSent = ProcessInfo.processInfo.systemUptime - lastSound < 0.25
            return liveSent
        }
        // A cold mic can deliver its first buffer during startEngine(), before capturing was set.
        if live && !wasOpen { onLive?() }
        self.onDevice = onDevice
        onDevice?(mic?.device.name)
        return live && wasOpen
    }

    /// Returns what's been recorded since the last cut and keeps recording (for back-to-back takes).
    package func cut() -> [Float] {
        lock.withLock {
            let taken = samples
            samples.removeAll(keepingCapacity: true)
            original = []
            return taken
        }
    }

    /// The last take at the microphone's own rate (call after `stop()`), or nil if it changed rate partway through.
    /// Taking it frees it.
    package func takeOriginal() -> OriginalAudio? {
        lock.withLock {
            defer { original = [] }
            guard let original, !original.isEmpty, originalRate > 0 else { return nil }
            return OriginalAudio(samples: original, sampleRate: originalRate)
        }
    }

    /// Ends the take and returns everything recorded. The microphone stays open if `readiness` says so.
    package func stop() -> [Float] {
        onDevice = nil
        let taken = lock.withLock {
            capturing = false
            let taken = samples
            samples = []
            if !keepingOriginal { original = [] }
            return taken
        }
        settle()
        return taken
    }

    // MARK: Engine

    /// A device can return after restart() ran out of retries. Readiness only applies between takes.
    package func prepareIfNeeded() {
        guard !running, readiness == .always || lock.withLock({ capturing }) else { return }
        restart()
    }

    /// Opens or closes the microphone to match `readiness` (between takes; a take in progress is left alone).
    private func settle() {
        guard !lock.withLock({ capturing }) else { return }
        coolDown?.cancel()
        coolDown = nil
        switch keepOpen {
        case .always:
            prepareIfNeeded()
        case .afterUse:
            guard running else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self, !self.lock.withLock({ self.capturing }) else { return }
                self.coolDown = nil
                self.stopEngine()
            }
            coolDown = work
            DispatchQueue.main.asyncAfter(deadline: .now() + MicReadiness.afterUseSeconds, execute: work)
        case .off:
            stopEngine()
        }
    }

    /// `readiness`, except that a Bluetooth microphone is never kept open: an open Bluetooth mic holds the headset in
    /// call mode, which makes everything it plays sound like a phone call. And nothing opens without permission.
    private var keepOpen: MicReadiness {
        guard readiness != .off, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              let device = mic?.device ?? AudioInputs.resolve(input), !device.bluetooth else { return .off }
        return readiness
    }

    private func startEngine() throws {
        let target = targetFormat
        var converter: AVAudioConverter?
        var converted: AVAudioPCMBuffer?
        // Opening blocks while the device starts (~430 ms for the Studio Display mic).
        mic = try HALInput(input: input) { [weak self] buffer in
            // Audio thread. The converter follows the device's format (its own rate: a named mic needn't match the
            // system input's, e.g. AirPods in call mode at 24 kHz).
            if buffer.format == target { self?.process(buffer, converted: buffer); return }
            if converter?.inputFormat != buffer.format { converter = AVAudioConverter(from: buffer.format, to: target) }
            guard let converter else { return }
            self?.convert(buffer, with: converter, output: &converted)
        }
        lock.withLock { lastBuffer = ProcessInfo.processInfo.systemUptime }
        running = true
        openDevice = mic?.device.id
        onDevice?(mic?.device.name)
        startWatchdog()
    }

    /// Closes the microphone. `HALInput.stop()` returns once its last callback has run.
    private func stopEngine() {
        mic?.stop()
        mic = nil
        guard running else { return }
        running = false
        openDevice = nil
        onDevice?(nil)
        watchdog?.invalidate()
        watchdog = nil
        lock.withLock {
            preroll.removeAll()
            originalPreroll.removeAll()
            lastSound = 0
        }
    }

    /// While the microphone is open: when its device changes under it (a new sample rate, a headset switching modes)
    /// the engine often says nothing and simply stops delivering audio. Reopen it.
    private func startWatchdog() {
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, self.running else { return }
            let silent = self.lock.withLock { ProcessInfo.processInfo.systemUptime - self.lastBuffer }
            guard silent > Self.silentLimit else { self.silentReopens = 0; return }
            guard self.silentReopens < 3 else { return }
            self.silentReopens += 1
            self.reopen("no audio for \(String(format: "%.1f", silent)) s")
        }
    }

    /// Mics connecting and disconnecting, and the system's input changing: if the mic this recorder means is now a
    /// different device (a named mic came back, or went and the system's input stands in), reopen on it.
    private func devicesChanged() {
        guard running else { prepareIfNeeded(); return }
        guard AudioInputs.resolve(input)?.id != openDevice else { return }
        reopen("microphone changed")
    }

    /// Reopens on the current device, keeping the take in progress.
    private func reopen(_ reason: String) {
        NSLog("VoiceTools: reopening the microphone \(input) (\(reason))")
        stopEngine()
        restart()
    }

    /// Reopens the microphone after a device change, for the take in progress or to keep it open. A device that's
    /// just connected (or a headset switching to call mode) can take a moment to report a usable format.
    private func restart(attempt: Int = 1) {
        guard !running else { return }
        let inTake = lock.withLock { capturing }
        guard inTake || keepOpen != .off else { return }
        do {
            try startEngine()
            if !inTake { settle() }
        } catch {
            guard attempt < 5 else {
                NSLog("VoiceTools: microphone didn't restart after a device change: \(error)")
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.restart(attempt: attempt + 1) }
        }
    }

    /// HAL serializes callbacks. Reuse the output until a larger block arrives.
    private func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter, output: inout AVAudioPCMBuffer?) {
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        if (output?.frameCapacity ?? 0) < capacity {
            output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity)
        }
        guard let out = output else { return }
        out.frameLength = 0

        var consumed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        if error == nil { process(buffer, converted: out) }
    }

    private func process(_ buffer: AVAudioPCMBuffer, converted: AVAudioPCMBuffer) {
        guard let channel = converted.floatChannelData?[0], converted.frameLength > 0,
              let rawChannel = buffer.floatChannelData?[0] else { return }
        let block = UnsafeBufferPointer(start: channel, count: Int(converted.frameLength))
        let sound = block.contains { abs($0) > 1e-6 }
        // The HAL buffer is valid until this callback returns. Copy it only for preroll or Save audio.
        let raw = UnsafeBufferPointer(start: rawChannel, count: Int(buffer.frameLength))
        let rate = buffer.format.sampleRate
        var nowLive = false
        let inTake = lock.withLock {
            let now = ProcessInfo.processInfo.systemUptime
            lastBuffer = now
            if sound { lastSound = now }
            if rate != originalRate {
                if capturing, original?.isEmpty == false { original = nil }
                originalPreroll.removeAll()
                originalRate = rate
            }
            guard capturing else {
                // Between takes: keep only the last half second or so.
                preroll.append(contentsOf: block)
                let keep = Int(Self.sampleRate * Self.prerollSeconds)
                if preroll.count > keep * 2 { preroll.removeFirst(preroll.count - keep) }
                originalPreroll.append(contentsOf: raw)
                let keepOriginal = Int(rate * Self.prerollSeconds)
                if originalPreroll.count > keepOriginal * 2 { originalPreroll.removeFirst(originalPreroll.count - keepOriginal) }
                return false
            }
            samples.append(contentsOf: block)
            if keepingOriginal { original?.append(contentsOf: raw) }
            onSamples?(Array(block))  // Only live transcription needs the block beyond this callback.
            if sound, !liveSent { liveSent = true; nowLive = true }
            return true
        }
        if nowLive { onLive?() }
        if inTake, let onLevel {
            let rms = sqrt(block.reduce(0) { $0 + $1 * $1 } / Float(block.count))
            onLevel(min(1, rms * 12))
        }
    }
}

/// A take as the microphone delivered it: mono (the channel that carries sound), at its own rate.
package struct OriginalAudio: Sendable {
    package init(samples: [Float], sampleRate: Double) {
        self.samples = samples
        self.sampleRate = sampleRate
    }
    package let samples: [Float]
    package let sampleRate: Double
    package var seconds: Double { Double(samples.count) / sampleRate }
}

package enum WAV {
    /// Encodes 16 kHz mono float samples as a 16-bit PCM WAV file.
    package static func encode(_ samples: [Float], sampleRate: Int = 16_000) -> Data {
        var data = Data(capacity: 44 + samples.count * 2)
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let byteCount = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); append(36 + byteCount)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(byteCount)
        // Write the PCM payload in one allocation. Appending two bytes at a time dominated long uploads.
        let offset = data.count
        data.count += Int(byteCount)
        data.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
            for (i, sample) in samples.enumerated() {
                let pcm = Int16(max(-1, min(1, sample)) * Float(Int16.max))
                bytes.storeBytes(of: pcm.littleEndian, toByteOffset: offset + i * 2, as: Int16.self)
            }
        }
        return data
    }
}
