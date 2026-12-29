import XCTest

@testable import VoicePipesCore

final class MicrophoneTests: XCTestCase {
  func testSpeechThenPauseAndReuse() async throws {
    let gate = LevelGate()
    gate.add(0.01)
    XCTAssertFalse(gate.heardSpeech)
    XCTAssertFalse(gate.done)
    gate.add(0.2)
    XCTAssertTrue(gate.heardSpeech)
    XCTAssertFalse(gate.done)
    try await Task.sleep(for: .milliseconds(1250))
    XCTAssertTrue(gate.done)
    gate.add(0.3)
    XCTAssertFalse(gate.done)
    gate.reset()
    XCTAssertFalse(gate.heardSpeech)
    XCTAssertFalse(gate.done)
  }

  @MainActor func testIdleStopNeedsNoPermission() {
    let mic = Microphone()
    mic.cancel()
    XCTAssertTrue(mic.finish().isEmpty)
    XCTAssertFalse(mic.heardSpeech)
    ReadAloud().stop()
  }
}
