import Foundation

public enum SpeechLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case easternArmenian = "hy"
    public var model: String { self == .english ? "parakeet" : "lapillus" }
}

/// Input and synthesis are local. Multiple requests share the loaded model in this process.
public enum Speech {
    private static let parakeet = ParakeetService()

    public static func prepare(_ language: SpeechLanguage) async throws {
        switch language {
        case .english:
            await parakeet.load()
            guard await parakeet.state == .ready else { throw ParakeetError.notLoaded }
        case .easternArmenian:
            try await Lapillus.shared.prepare()
            try await voice.prepare()
        }
    }

    public static func transcribe(_ mono16k: [Float], language: SpeechLanguage) async throws -> String {
        switch language {
        case .english: return try await parakeet.transcribe(mono16k)
        case .easternArmenian: return try await Lapillus.shared.transcribe(mono16k)
        }
    }

    public static func synthesize(_ text: String) async throws -> [Float] {
        try await voice.render(text)
    }

    private static let voice = Voice()
    private actor Voice {
        private var ready = false
        func prepare() throws {
            if !ready {
                try CatalogModel.gor.install()
                ready = true
            }
        }
        func render(_ text: String) throws -> [Float] {
            try prepare()
            try Task.checkCancellation()
            return try Gor.samples(text)
        }
    }
}
