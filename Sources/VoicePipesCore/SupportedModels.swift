/// Reviewed model releases, compiled into the signed app. Update pins only after a speech test.
/// All expected artifacts must match. Experimental imports never contribute trusted hashes.
package extension CatalogModel {
    var repository: String {
        switch self {
        case .lapillus: "kuberstar-com/lapillus-v2-coreml"
        case .gor: "davit312/piper-TTS-Armenian"
        }
    }

    var revision: String {
        switch self {
        case .lapillus: "f2230342e7738e5d9e118831121fe3ff05d7d2ce"
        case .gor: "9d44033fd58c903a3d21f6b3da7dc0a6b6e1df9f"
        }
    }

    var files: [(path: String, bytes: Int64, sha256: String)] {
        switch self {
        case .lapillus:
            [
                ("Encoder.mlmodelc/analytics/coremldata.bin", 243, "854b07d3796a5737b4a33865ec12273b9d77d308d14bd26b2ff2b9596325d6c6"),
                ("Encoder.mlmodelc/coremldata.bin", 582, "81b56f84b81d803e8053e0ad952c46b693ef8eb019f827989da8e2925c15c4f9"),
                ("Encoder.mlmodelc/metadata.json", 13658, "49fd392891234932267239c86f5a7d4b82b15d6329eaf2b984864a3e01095b32"),
                ("Encoder.mlmodelc/model.mil", 3184127, "6de5e4a5eb1c5e6d457b2cdface417ad9b139b48df763bb84156d0a7c3a83625"),
                ("Encoder.mlmodelc/weights/weight.bin", 479404992, "21dea5dbade67b082ee9f24b0a5f14e40df414d194e373354b65ea45a437eaa4"),
                ("decoder.json", 877, "2b2b0179d55f59c1c22ec42aed943c635e45f9d92393e7ee61091ebe032364aa"),
                ("decoder.bin", 20010500, "6a46b7bdd7f91b30c7b5896eb5a4c088aa86d9e034c3f98d413f7fc24fa078b0"),
                ("vocab.txt", 12946, "221b1dd978a2d8f4fe8a8e185e400c09f98d71c887de9099cb2f1154d321416b"),
            ]
        case .gor:
            [
                ("v3/hy_AM-gor-medium.onnx", 63511038, "1c91fc33fecbbfc6b7921f9d11fd7487a859053a3a1987147f5c361155b89e7c"),
                ("v3/hy_AM-gor-medium.onnx.json", 7090, "955e32363a4636fa13ca6b0cf70d12ac2f2745470b026e0919cd33d5f82cb19c"),
            ]
        }
    }

    var name: String { self == .lapillus ? "Lapillus v2" : "Gor v3" }
    var language: String { "Eastern Armenian" }
    var locale: String { "hy-AM" }
    var task: String { self == .lapillus ? "transcription" : "speech" }
    var adapter: String { self == .lapillus ? "lapillus" : "piper" }
}
