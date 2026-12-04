import Foundation

struct LocalASRModelDescriptor: Identifiable, Sendable {
    enum Kind: String, Sendable { case downloaded, osManaged }
    struct File: Equatable, Sendable {
        let name: String
        let bytes: Int64
        let sha256: String
        let url: URL
    }
    let selection: LocalASRSelection
    let displayName: String
    let kind: Kind
    let minimumMacOS: Int
    let languages: [String]
    let license: String
    let attribution: String
    let sourceURL: URL
    let files: [File]
    var id: String { selection.engineID }
    var downloadBytes: Int64 { files.reduce(0) { $0 + $1.bytes } }
}

enum LocalASRCatalog {
    static let moonshineSDKVersion = "0.1.6"
    static let appleSpeech = LocalASRModelDescriptor(
        selection: .appleSpeech, displayName: "Apple Speech", kind: .osManaged,
        minimumMacOS: 26, languages: [], license: "Apple system framework",
        attribution: "Apple Speech framework; OS-managed language assets",
        sourceURL: URL(string: "https://developer.apple.com/documentation/speech/speechtranscriber")!, files: [])

    static let moonshineGermanSmall = LocalASRModelDescriptor(
        selection: .moonshineGermanSmall, displayName: "Moonshine German Small Streaming", kind: .downloaded,
        minimumMacOS: 14, languages: ["de"], license: "MIT",
        attribution: "Moonshine AI, Moonshine Voice \(moonshineSDKVersion); German Small Streaming (2026-08-24)",
        sourceURL: URL(string: "https://github.com/moonshine-ai/moonshine/releases/tag/v\(moonshineSDKVersion)")!,
        files: moonshineFiles)

    static let models = [appleSpeech, moonshineGermanSmall]

    static func model(for selection: LocalASRSelection) -> LocalASRModelDescriptor? {
        models.first { $0.selection == selection }
    }

    static func capabilities(for selection: LocalASRSelection) -> TranscriptionCapabilities? {
        guard let model = model(for: selection) else { return nil }
        return .init(streamsPartialText: true, needsNetwork: false,
                     wordTimestamps: false, confidence: false, speakerLabels: false, detectsLanguage: false,
                     revisablePartials: true, assetsManagedByOS: model.kind == .osManaged,
                     minimumMacOS: model.minimumMacOS, languages: model.languages, finalTextTrusted: true)
    }

    // Publisher supplies CRC32C. SHA256 pins were computed from the dated artifacts and
    // validated by the synthetic load/replay gate; they are app-side pins, not publisher SHA256.
    private static let moonshineModelURL = URL(
        string: "https://download.moonshine.ai/model/small-streaming-de/quantized_26_08_24/")!

    private static let moonshineFiles: [LocalASRModelDescriptor.File] = [
        .init(name: "adapter.ort", bytes: 2869296,
              sha256: "be438a3eb12ba3697a9e474d20f899e52d8e27b43a6fc4c4c809d2a099646744",
              url: moonshineModelURL.appendingPathComponent("adapter.ort")),
        .init(name: "cross_kv.ort", bytes: 5358752,
              sha256: "0c329cbf001bebbb9e34835e95676b9eb29e010405da46f65af511b8da16620e",
              url: moonshineModelURL.appendingPathComponent("cross_kv.ort")),
        .init(name: "decoder_kv.ort", bytes: 61314512,
              sha256: "7da8ac9a1da2a486158ccde88c756fd876bf7f11ef1c2ba14b80e8edcd30028c",
              url: moonshineModelURL.appendingPathComponent("decoder_kv.ort")),
        .init(name: "encoder.ort", bytes: 44358376,
              sha256: "f31ef482f940e23af87906aeec986bf2e0a4862cad577bbc745264caab5a1858",
              url: moonshineModelURL.appendingPathComponent("encoder.ort")),
        .init(name: "frontend.model.ort", bytes: 26776,
              sha256: "a93453223d93aa41d21691568cde3a01125fe00710a5f7004a825e1a322d3025",
              url: moonshineModelURL.appendingPathComponent("frontend.model.ort")),
        .init(name: "frontend.weights.ort", bytes: 7769280,
              sha256: "8b417e2e0ee762e34d7163d24383823bb8bd1d037fb6966c32b3f86a3de4961f",
              url: moonshineModelURL.appendingPathComponent("frontend.weights.ort")),
        .init(name: "streaming_config.json", bytes: 512,
              sha256: "12d16c7f5ea6734d197b79baf47914ea7e996d6fca8d303a19aca10d0617cecc",
              url: moonshineModelURL.appendingPathComponent("streaming_config.json")),
        .init(name: "tokenizer.bin", bytes: 103319,
              sha256: "5725ad3771a1339802f8cebeda0fa8f7723f5282b1ee726c2544774d7399b9a7",
              url: moonshineModelURL.appendingPathComponent("tokenizer.bin"))
    ]
}
