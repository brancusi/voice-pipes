import AVFoundation

/// A single in-memory take. Clients own the trigger and permission UI.
/// With readiness off the hardware closes on every finish or cancel.
@MainActor public final class Microphone {
  private let recorder: AudioRecorder
  private let gate = LevelGate()
  private var active = false

  public init(input: String = "system") {
    recorder = AudioRecorder(input: input)
    recorder.onLevel = { [gate] level in gate.add(level) }
  }

  public var heardSpeech: Bool { gate.heardSpeech }
  public var finishedSpeaking: Bool { gate.done }

  public func start() throws {
    guard !active else { throw LocalModelFailure("Already recording.") }
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
      throw RecorderError.permission
    }
    gate.reset()
    try recorder.start()
    active = true
  }

  public func finish() -> [Float] {
    guard active else { return [] }
    active = false
    return recorder.stop()
  }

  public func cancel() { _ = finish() }
}

/// Voice Pipes' one-shot level gate. Use a monotonic clock and lock both reads and writes.
package final class LevelGate: @unchecked Sendable {
  private let silence: TimeInterval
  package init(silence: TimeInterval = 1.2) { self.silence = silence }
  private let lock = NSLock()
  private var lastLoud: TimeInterval?
  func reset() { lock.withLock { lastLoud = nil } }
  package func add(_ level: Float) {
    if level > 0.08 { lock.withLock { lastLoud = ProcessInfo.processInfo.systemUptime } }
  }
  package var heardSpeech: Bool { lock.withLock { lastLoud != nil } }
  package var done: Bool {
    lock.withLock {
      guard let lastLoud else { return false }
      return ProcessInfo.processInfo.systemUptime - lastLoud > silence
    }
  }
}
