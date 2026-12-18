import SwiftUI

struct TypingBoard: View {
    let typing: TypingSession
    var recording = false
    var message = ""
    var offer = ""
    var otherVersion: String?
    var accept: (() -> Void)?
    var dismiss: (() -> Void)?
    var showOptions: (() -> Void)?
    var hide: (() -> Void)?
    @State private var choosing = false

    var body: some View {
        Group {
            if typing.revision.visible {
                RevisionPanel(revision: typing.revision)
            } else if typing.choosingInput {
                InputChoice(typing: typing, recording: recording, message: message, offer: offer,
                            otherVersion: otherVersion, startTyping: { typing.choosingInput = false }, dismiss: dismiss,
                            accept: accept, hide: hide)
            } else {
                letters
            }
        }.buttonStyle(.plain)
            .onChange(of: recording, initial: true) { typing.voiceActive = recording }
            .onDisappear { typing.revision.close() }
    }

    private var letters: some View {
        GeometryReader { proxy in
            let space = KeySpace(proxy)
            let oneHand = typing.options.layout == .left || typing.options.layout == .right
            let limit = space.divided ? (space.width - space.gutter) / 2 : space.width
            let compactWidth = min(limit, max(306, min(370, space.width * 0.84)))
            let width = oneHand ? min(space.width, compactWidth) : space.width
            let split = !oneHand && space.width >= 560 &&
                (typing.options.layout == .automatic || space.divided)
            VStack(spacing: 0) {
                rail.frame(height: 38)
                field(split: split).zIndex(1)
            }
            .frame(width: width, height: proxy.size.height)
            .frame(width: space.width, alignment: typing.options.layout == .right ? .trailing : .leading)
            .offset(x: space.offset)
        }
        .background(Ink.keyboard.ignoresSafeArea(edges: .bottom))
        .foregroundStyle(.primary)
        .fontDesign(.rounded)
        .buttonStyle(.plain)
        .onChange(of: message) { choosing = false }
        .onChange(of: offer) { choosing = false }
    }

    private var showingNotice: Bool { !offer.isEmpty || !message.isEmpty || recording }

    private func field(split: Bool) -> some View {
        KeyField(uppercase: typing.uppercase, keyboardType: typing.keyboardType,
                 returnKey: typing.returnKey, needsGlobe: typing.needsGlobe,
                 split: split, recording: recording, feedback: typing.options.feedback, action: typing.handle)
    }

    @ViewBuilder private var rail: some View {
        if showingNotice {
            HStack(spacing: 4) {
                Image(systemName: recording ? "waveform" : "text.bubble")
                    .foregroundStyle(recording ? Ink.violet : Color.primary)
                Text(offer.isEmpty ? message : offer)
                    .lineLimit(1).truncationMode(.head).frame(maxWidth: .infinity, alignment: .leading)
                if !offer.isEmpty, let accept {
                    Button("einfügen", action: accept).fontWeight(.bold).foregroundStyle(Ink.violet)
                }
                if let dismiss { tool("xmark", "schließen", dismiss) }
            }
            .font(.subheadline).padding(.leading, 12).foregroundStyle(.primary)
        } else if choosing {
            HStack(spacing: 0) {
                ForEach(ThumbLayout.allCases, id: \.self) { position in
                    Button(position.rawValue) { typing.options.layout = position; choosing = false }
                        .frame(maxWidth: .infinity).font(.caption.bold()).lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                tool("xmark", "zurück") { choosing = false }
            }
        } else {
            HStack(spacing: 0) {
                tool("rectangle.split.2x1", "tastatur ausrichten") { choosing = true }
                if typing.suggestions.isEmpty {
                    RevisionButtons(typing: typing)
                } else {
                    RevisionButtons(typing: typing, compact: true)
                    ForEach(typing.suggestions, id: \.self) { word in
                        Button { typing.choose(word) } label: {
                            Text(word).font(.subheadline).lineLimit(1).minimumScaleFactor(0.75)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .contentShape(Rectangle())
                        }
                    }
                }
                if let showOptions, typing.suggestions.isEmpty {
                    tool("slider.horizontal.3", "anpassen", showOptions)
                }
                if let hide { tool("keyboard.chevron.compact.down", "tastatur ausblenden", hide) }
            }
        }
    }

    private func tool(_ image: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: image).font(.body.weight(.medium))
                .frame(width: 44, height: 38).contentShape(Rectangle())
        }.accessibilityLabel(label)
    }
}

/// Keep the thumb clusters on either side of the actual fold, including asymmetric windows.
struct KeySpace {
    var width: CGFloat
    var offset: CGFloat = 0
    var divided = false
    var gutter: CGFloat = 12

    init(_ geometry: GeometryProxy) {
        width = geometry.size.width
        #if compiler(>=6.4)
        if #available(iOS 27.1, *),
           let fold = geometry.reservedRegions(kind: .division).first(where: {
               $0.isActive && $0.frame.height > $0.frame.width
           }) {
            divided = true
            let left = fold.frame.midX
            gutter = max(20, fold.frame.width + 8)
            let right = width - left
            let span = 2 * min(left, right)
            if span >= 560 {
                width = span
                offset = left - span / 2
            } else if max(left, right) >= 300 {
                gutter = 12
                offset = left >= right ? 0 : fold.frame.maxX
                width = left >= right ? fold.frame.minX : width - offset
            }
        }
        #endif
    }
}
