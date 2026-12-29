import AVFoundation

/// One local playback channel per client. Stopping invalidates pending synthesis too.
@MainActor public final class ReadAloud {
  public init() {}
  private var generation = 0
  private var engine: AVAudioEngine?
  private var speaker: AVSpeechSynthesizer?
  public func stop() {
    generation += 1
    engine?.stop()
    engine = nil
    speaker?.stopSpeaking(at: .immediate)
    speaker = nil
  }

  public func speak(_ text: String, armenian: Bool) async throws {
    stop()
    let token = generation
    defer { if token == generation { stop() } }
    if !armenian {
      let synth = AVSpeechSynthesizer()
      speaker = synth
      let sentence = AVSpeechUtterance(string: text)
      sentence.voice = AVSpeechSynthesisVoice(language: "en-US")
      synth.speak(sentence)
      repeat { try await Task.sleep(for: .milliseconds(150)) } while synth.isSpeaking
      return
    }
    let samples = try await Speech.synthesize(text)
    try Task.checkCancellation()
    guard generation == token else { throw CancellationError() }
    guard let format = AVAudioFormat(standardFormatWithSampleRate: 22050, channels: 1),
      let buffer = AVAudioPCMBuffer(
        pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
      let channel = buffer.floatChannelData?[0]
    else { throw CocoaError(.fileReadCorruptFile) }
    buffer.frameLength = buffer.frameCapacity
    channel.update(from: samples, count: samples.count)
    let output = AVAudioEngine()
    let player = AVAudioPlayerNode()
    output.attach(player)
    output.connect(player, to: output.mainMixerNode, format: format)
    engine = output
    try output.start()
    player.play()
    await player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack)
    output.stop()
  }
}
