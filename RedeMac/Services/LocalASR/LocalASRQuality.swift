import Foundation

enum LocalASRBuild {
    static var current: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unbundled"
        return "\(version)(\(build))"
    }
}

enum LocalASRQuality {
    // Both adapters finish the complete input before returning an authoritative final.
    // This permits skipping a duplicate file pass; it is not a factual-accuracy guarantee.
    // The synthetic critical-fact corpus retains the observed name/email errors.
    static let moonshineFinalTextTrusted = true
    static let appleFinalTextTrusted = true
}
