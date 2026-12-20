import SwiftUI

struct BoardSuggestions: View {
    let typing: TypingSession
    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(typing.suggestions.prefix(max(1, Int(proxy.size.width / 100))), id: \.self) { word in
                    Button { typing.choose(word) } label: {
                        Text(word).font(.subheadline).lineLimit(1).minimumScaleFactor(0.86)
                            .padding(.horizontal, 4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                }
            }
        }
    }
}
