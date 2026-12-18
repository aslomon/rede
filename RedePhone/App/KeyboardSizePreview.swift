import SwiftUI

/// The preview uses the same layout, key widths, alphabet and sizing as the editor.
struct KeyboardSizePreview: View {
    let options: KeyboardOptions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var height: CGFloat {
        options.height(short: false, choosing: false) - options.railHeight
    }

    var body: some View {
        GeometryReader { proxy in
            let reference = min(430, max(320, proxy.size.width + 64))
            let width = options.layout == .left || options.layout == .right
                ? min(reference, max(320, reference * 0.86)) : reference
            let alignment: Alignment = options.layout == .right ? .trailing : .leading
            let scale = min(proxy.size.width / reference, proxy.size.height / height)
            let strip = options.entry == .edge ? MicrophoneStrip.width(for: width) : 0
            ZStack(alignment: .trailing) {
                KeyField(uppercase: false, keyboardType: .default, returnKey: .default,
                         needsGlobe: true, split: false, recording: false, feedback: false,
                         largerLetters: options.largerLetters, numberRow: options.numberRow,
                         compactAlphabet: options.compactAlphabet, previews: options.previews,
                         showsMicrophone: options.entry == .chooser, handleWidth: strip) { _ in }
                if options.entry == .edge {
                    MicrophoneStrip().frame(width: strip)
                }
            }
            .frame(width: width, height: height)
            .frame(width: reference, alignment: alignment)
            .scaleEffect(scale)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .frame(height: height * 0.82)
        .background(Ink.keyboard, in: .rect(cornerRadius: 16))
        .clipShape(.rect(cornerRadius: 16))
        .allowsHitTesting(false)
        .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: KeyboardAdjustments(options))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("tastaturvorschau")
        .accessibilityValue(options.size.rawValue + ", " + options.layout.rawValue)
    }
}
