import CoreMedia
import Foundation

/// Builds one transcript out of SpeechTranscriber results, honouring each
/// result's audio range so no earlier section is duplicated or dropped.
///
/// Rules:
/// - A final result is kept forever. It replaces final segments it overlaps
///   (a re-delivery of the same range) and every volatile segment it overlaps.
/// - A volatile result replaces only volatile segments it overlaps, so a
///   volatile hypothesis never touches finalised text.
/// - Segments are ordered by start time; results without a usable range are
///   ordered by arrival after everything with a range.
struct TranscriptAssembler {
    private struct Segment {
        var start: Double
        var end: Double
        var text: String
        var isFinal: Bool
        var hasRange: Bool
        var arrival: Int
    }

    private var segments: [Segment] = []
    private var arrivalCounter = 0
    /// Audio time (seconds) up to which the analyzer has finalised results; -1 = none yet.
    private var finalizedThrough: Double = -1
    private let joinsWithoutSpaces: Bool

    init(language: String) {
        let code = Locale(identifier: language).language.languageCode?.identifier ?? ""
        joinsWithoutSpaces = ["zh", "ja", "th", "yue", "lo", "km", "my"].contains(code)
    }

    /// Text of finalised results only.
    var finalText: String { join(segments.filter(\.isFinal)) }

    /// Finalised plus volatile text in audio order.
    var fullText: String { join(segments) }

    mutating func apply(range: CMTimeRange, finalizedThrough finalization: CMTime, text: String, isFinal: Bool) {
        arrivalCounter += 1
        let hasRange = range.start.isNumeric && range.duration.isNumeric
        let start = hasRange ? range.start.seconds : 0
        let end = hasRange ? max(start, range.end.seconds) : 0
        advanceWatermark(finalization, isFinal: isFinal, rangeEnd: hasRange ? end : nil)
        if hasRange && !isFinal && end <= finalizedThrough { return }  // stale hypothesis
        if hasRange {
            segments.removeAll { existing in
                existing.hasRange
                    && (isFinal || !existing.isFinal)
                    && Self.overlaps(existing.start, existing.end, start, end)
            }
        } else if !isFinal {
            segments.removeAll { !$0.hasRange && !$0.isFinal }
        }
        segments.append(Segment(start: start, end: end, text: text, isFinal: isFinal,
                                hasRange: hasRange, arrival: arrivalCounter))
        segments.sort(by: Self.isOrdered)
    }

    // MARK: - Private

    /// Everything before the watermark is final, so volatile text that ends there is stale.
    private mutating func advanceWatermark(_ finalization: CMTime, isFinal: Bool, rangeEnd: Double?) {
        if finalization.isNumeric { finalizedThrough = max(finalizedThrough, finalization.seconds) }
        if isFinal, let rangeEnd { finalizedThrough = max(finalizedThrough, rangeEnd) }
        segments.removeAll { !$0.isFinal && $0.hasRange && $0.end <= finalizedThrough }
    }

    private static func isOrdered(_ lhs: Segment, _ rhs: Segment) -> Bool {
        if lhs.hasRange != rhs.hasRange { return lhs.hasRange }
        if lhs.hasRange, lhs.start != rhs.start { return lhs.start < rhs.start }
        return lhs.arrival < rhs.arrival
    }

    /// Two ranges overlap when they share positive duration, or when a
    /// zero-length range lies strictly inside / exactly on the other's start.
    private static func overlaps(_ aStart: Double, _ aEnd: Double, _ bStart: Double, _ bEnd: Double) -> Bool {
        if aStart < bEnd && bStart < aEnd { return true }
        if aStart == aEnd { return bStart <= aStart && aStart < bEnd || (aStart == bStart && bStart == bEnd) }
        if bStart == bEnd { return aStart <= bStart && bStart < aEnd }
        return false
    }

    private func join(_ parts: [Segment]) -> String {
        var result = ""
        for part in parts {
            let piece = part.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !piece.isEmpty else { continue }
            if !result.isEmpty && !joinsWithoutSpaces { result += " " }
            result += piece
        }
        return result
    }
}
