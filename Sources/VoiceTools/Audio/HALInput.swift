import AudioToolbox
@preconcurrency import AVFoundation
import CoreAudio

/// One microphone, opened input-only through Core Audio's HAL unit. AVAudioEngine runs input and output as one unit on
/// macOS, so a headset switching modes on the output side (AirPods going in and out of call mode) stalled a mic on a
/// different device, and dropping an engine mid-change crashed in its own listener. This unit never touches output.
///
/// It delivers one channel: the one that carries sound. An interface can put its only mic on its second channel and
/// send digital silence on the first (a MixPre-6 with the mic on input 2), so always taking the first recorded nothing.
final class HALInput {
    /// What `onBuffer` gets: mono Float32 at the device's own rate (the HAL unit can't convert rates).
    let format: AVAudioFormat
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

    /// Opens and starts `device`. Throws if it has no usable format right now (connecting, or switching modes).
    init(device: AudioDeviceID, onBuffer: @escaping (AVAudioPCMBuffer) -> Void) throws {
        let (unit, deviceFormat) = try Self.open(device)
        let frames = Self.maxFrames(unit)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: deviceFormat, frameCapacity: frames),
              let format = AVAudioFormat(standardFormatWithSampleRate: deviceFormat.sampleRate, channels: 1),
              let mono = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
            AudioComponentInstanceDispose(unit)
            throw RecorderError.noFormat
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
        try Self.check("callback", AudioUnitSetProperty(unit, kAudioOutputUnitProperty_SetInputCallback, kAudioUnitScope_Global, 0,
                                                        &callback, UInt32(MemoryLayout<AURenderCallbackStruct>.size)))
        try Self.check("initialize", AudioUnitInitialize(unit))
        try Self.check("start", AudioOutputUnitStart(unit))
    }

    deinit { stop() }

    /// Stops the device (synchronously: no callback runs after this returns) and releases the unit.
    func stop() {
        guard !stopped else { return }
        stopped = true
        AudioOutputUnitStop(unit)
        AudioUnitUninitialize(unit)
        AudioComponentInstanceDispose(unit)
    }

    /// An input-only HAL unit on `device`, delivering Float32 at the device's rate and channel count.
    private static func open(_ device: AudioDeviceID) throws -> (AudioUnit, AVAudioFormat) {
        var description = AudioComponentDescription(componentType: kAudioUnitType_Output, componentSubType: kAudioUnitSubType_HALOutput,
                                                    componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0,
                                                    componentFlagsMask: 0)
        guard let component = AudioComponentFindNext(nil, &description) else { throw HALError.status("find", -1) }
        var made: AudioUnit?
        try check("new", AudioComponentInstanceNew(component, &made))
        guard let unit = made else { throw HALError.status("new", -1) }
        do {
            var on: UInt32 = 1, off: UInt32 = 0
            try check("input", AudioUnitSetProperty(unit, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, 1, &on, 4))
            try check("output", AudioUnitSetProperty(unit, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Output, 0, &off, 4))
            var device = device
            try check("device", AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device,
                                                     UInt32(MemoryLayout<AudioDeviceID>.size)))
            var hardware = AudioStreamBasicDescription()
            var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
            try check("format", AudioUnitGetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 1, &hardware, &size))
            // Mid-change (a headset connecting, or switching to call mode) a device can report no channels or 0 Hz.
            guard hardware.mSampleRate > 0, hardware.mChannelsPerFrame > 0,
                  let format = AVAudioFormat(standardFormatWithSampleRate: hardware.mSampleRate, channels: hardware.mChannelsPerFrame)
            else { throw RecorderError.noFormat }
            var client = format.streamDescription.pointee
            try check("client", AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 1, &client,
                                                     UInt32(MemoryLayout<AudioStreamBasicDescription>.size)))
            return (unit, format)
        } catch {
            AudioComponentInstanceDispose(unit)
            throw error
        }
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

    private static func check(_ step: String, _ status: OSStatus) throws {
        guard status == noErr else { throw HALError.status(step, status) }
    }
}

enum HALError: LocalizedError {
    case status(String, OSStatus)

    var errorDescription: String? {
        switch self {
        case .status(let step, let status): "The microphone couldn't open (\(step): \(status))."
        }
    }
}
