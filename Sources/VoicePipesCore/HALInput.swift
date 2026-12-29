import AudioToolbox
@preconcurrency import AVFoundation
import CoreAudio

/// One microphone, opened input-only through Core Audio's HAL unit. AVAudioEngine runs input and output as one unit on
/// macOS, so a headset switching modes on the output side (AirPods going in and out of call mode) stalled a mic on a
/// different device, and dropping an engine mid-change crashed in its own listener. This unit never touches output.
///
/// It delivers one channel: the one that carries sound. An interface can put its only mic on its second channel and
/// send digital silence on the first (a MixPre-6 with the mic on input 2), so always taking the first recorded nothing.
package final class HALInput {
    /// The actual mic, including when a disconnected named input falls back to the system's.
    package let device: AudioInputs.Device
    /// What `onBuffer` gets: mono Float32 at the device's own rate (the HAL unit can't convert rates).
    package let format: AVAudioFormat
    private let unit: AudioUnit
    /// The device's channels, as rendered.
    private let buffer: AVAudioPCMBuffer
    /// The chosen channel, passed on.
    private let mono: AVAudioPCMBuffer
    /// Each channel's smoothed power, and the channel passed on (audio thread only).
    private var power: [Float]
    private var channel = 0
    private let onBuffer: (AVAudioPCMBuffer) -> Void
    private var stopped = false

    package init(input: String, onBuffer: @escaping (AVAudioPCMBuffer) -> Void) throws {
        let permission = AVCaptureDevice.authorizationStatus(for: .audio)
        guard permission != .denied, permission != .restricted else { throw RecorderError.permission }
        guard let device = AudioInputs.resolve(input) else { throw RecorderError.noInput }
        self.device = device
        let (unit, deviceFormat) = try Self.open(device)
        let frames = Self.maxFrames(unit)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: deviceFormat, frameCapacity: frames),
              let format = AVAudioFormat(standardFormatWithSampleRate: deviceFormat.sampleRate, channels: 1),
              let mono = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
            AudioComponentInstanceDispose(unit)
            throw RecorderError.buffers(device.name)
        }
        self.unit = unit
        self.format = format
        self.buffer = buffer
        self.mono = mono
        power = Array(repeating: 0, count: Int(deviceFormat.channelCount))
        self.onBuffer = onBuffer
        // Fully initialized from here, so a throw runs deinit, which releases the unit.
        var callback = AURenderCallbackStruct(inputProc: { refCon, flags, time, bus, frames, _ in
            Unmanaged<HALInput>.fromOpaque(refCon).takeUnretainedValue().render(flags, time, bus, frames)
        }, inputProcRefCon: Unmanaged.passUnretained(self).toOpaque())
        try device.check("callback", AudioUnitSetProperty(unit, kAudioOutputUnitProperty_SetInputCallback, kAudioUnitScope_Global, 0,
                                                         &callback, UInt32(MemoryLayout<AURenderCallbackStruct>.size)))
        try device.check("initialize", AudioUnitInitialize(unit))
        try device.check("start", AudioOutputUnitStart(unit))
    }

    deinit { stop() }

    /// Stops the device (synchronously: no callback runs after this returns) and releases the unit.
    package func stop() {
        guard !stopped else { return }
        stopped = true
        AudioOutputUnitStop(unit)
        AudioUnitUninitialize(unit)
        AudioComponentInstanceDispose(unit)
    }

    /// An input-only HAL unit on `device`, delivering Float32 at the device's rate and channel count.
    private static func open(_ device: AudioInputs.Device) throws -> (AudioUnit, AVAudioFormat) {
        var description = AudioComponentDescription(componentType: kAudioUnitType_Output, componentSubType: kAudioUnitSubType_HALOutput,
                                                    componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0,
                                                    componentFlagsMask: 0)
        guard let component = AudioComponentFindNext(nil, &description) else { throw RecorderError.unitUnavailable }
        var made: AudioUnit?
        try device.check("create", AudioComponentInstanceNew(component, &made))
        guard let unit = made else { throw RecorderError.unitUnavailable }
        do {
            var on: UInt32 = 1, off: UInt32 = 0
            try device.check("input", AudioUnitSetProperty(unit, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, 1, &on, 4))
            try device.check("output", AudioUnitSetProperty(unit, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Output, 0, &off, 4))
            var id = device.id
            try device.check("device", AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                                           &id, UInt32(MemoryLayout<AudioDeviceID>.size)))
            var hardware = AudioStreamBasicDescription()
            var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
            try device.check("format", AudioUnitGetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 1,
                                                           &hardware, &size))
            let formatError = RecorderError.format(device.name, hardware.mChannelsPerFrame, hardware.mSampleRate)
            guard let format = inputFormat(hardware) else { throw formatError }
            var client = format.streamDescription.pointee
            let status = AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 1,
                                              &client, UInt32(MemoryLayout<AudioStreamBasicDescription>.size))
            if status == kAudioUnitErr_FormatNotSupported { throw formatError }
            try device.check("client format", status)
            return (unit, format)
        } catch {
            AudioComponentInstanceDispose(unit)
            throw error
        }
    }

    private static func inputFormat(_ hardware: AudioStreamBasicDescription) -> AVAudioFormat? {
        let rate = hardware.mSampleRate, channels = hardware.mChannelsPerFrame
        // A device changing modes can temporarily report 0 Hz or no channels.
        guard rate.isFinite, rate > 0, channels > 0 else { return nil }
        if channels <= 2 { return AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels) }
        // AVAudioFormat requires a layout above stereo. Keep the interface's numbered inputs in order so
        // follow() can choose the mic from all of them. The layout tag stores the count in its low 16 bits.
        guard channels <= UInt16.max,
              let layout = AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | channels)
        else { return nil }
        return AVAudioFormat(standardFormatWithSampleRate: rate, channelLayout: layout)
    }

    private static func maxFrames(_ unit: AudioUnit) -> AVAudioFrameCount {
        var frames: UInt32 = 0
        var size = UInt32(4)
        AudioUnitGetProperty(unit, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0, &frames, &size)
        return max(frames, 4096)
    }

    private func render(_ flags: UnsafeMutablePointer<AudioUnitRenderActionFlags>, _ time: UnsafePointer<AudioTimeStamp>,
                        _ bus: UInt32, _ frames: UInt32) -> OSStatus {
        guard frames <= buffer.frameCapacity else { return noErr }
        buffer.frameLength = frames
        let list = buffer.mutableAudioBufferList
        let abl = UnsafeMutableAudioBufferListPointer(list)
        for i in 0..<abl.count { abl[i].mDataByteSize = frames * UInt32(MemoryLayout<Float>.size) }
        let status = AudioUnitRender(unit, flags, time, bus, frames, list)
        guard status == noErr, let channels = buffer.floatChannelData, let out = mono.floatChannelData?[0] else { return status }
        if power.count > 1 { follow(channels, Int(frames)) }
        out.update(from: channels[channel], count: Int(frames))
        mono.frameLength = frames
        onBuffer(mono)
        return status
    }

    /// Moves to another channel when it's been clearly louder (12 dB) for a while, so a stereo pair doesn't flip
    /// between its sides, but a silent first channel is left within the first few blocks.
    private func follow(_ channels: UnsafePointer<UnsafeMutablePointer<Float>>, _ frames: Int) {
        guard frames > 0 else { return }
        for c in power.indices {
            var sum: Float = 0
            for i in 0..<frames { sum += channels[c][i] * channels[c][i] }
            power[c] = power[c] * 0.9 + sum / Float(frames) * 0.1
        }
        if let loudest = power.indices.max(by: { power[$0] < power[$1] }), loudest != channel,
           power[loudest] > power[channel] * 16, power[loudest] > 1e-10 { channel = loudest }
    }
}

private extension AudioInputs.Device {
    func check(_ step: String, _ status: OSStatus) throws {
        guard status == noErr else { throw RecorderError.coreAudio(name, step, status) }
    }
}

/// Keep the cause and the next step short enough for one HUD line each.
package enum RecorderError: LocalizedError {
    case permission, noInput, unitUnavailable
    case format(String, UInt32, Double)
    case buffers(String)
    case coreAudio(String, String, OSStatus)

    package var errorDescription: String? {
        switch self {
        case .permission: "Microphone access is blocked."
        case .noInput: "No microphone found."
        case .unitUnavailable: "macOS couldn't create a microphone input."
        case .format(let name, 0, _): "\(name) reported no input channels."
        case .format(let name, _, let rate) where !rate.isFinite || rate <= 0: "\(name) reported no valid sample rate."
        case .format(let name, let channels, let rate):
            "Can't open \(name) (\(channels) \(channels == 1 ? "channel" : "channels") at \(String(format: "%g", rate / 1000)) kHz)."
        case .buffers(let name): "Couldn't prepare audio buffers for \(name)."
        case .coreAudio(let name, let step, let status): "Can't open \(name) (\(step), error \(status))."
        }
    }

    package var recoverySuggestion: String? {
        switch self {
        case .permission: "Allow Voice Pipes in System Settings → Privacy & Security → Microphone."
        case .noInput: "Connect a mic or select one in System Settings → Sound → Input."
        case .unitUnavailable, .buffers: "Quit and reopen Voice Pipes, then try again."
        case .format(_, let channels, let rate) where channels == 0 || !rate.isFinite || rate <= 0:
            "Wait a moment and retry. If this persists, reconnect the mic."
        case .format(_, let channels, _) where channels > 2:
            "Try a stereo input format in Audio MIDI Setup or choose another mic."
        case .format: "Check the input format in Audio MIDI Setup or choose another mic."
        case .coreAudio: "Reconnect the mic or choose another input in Setup → Microphone."
        }
    }
}
