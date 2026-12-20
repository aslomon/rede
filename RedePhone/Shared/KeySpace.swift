import SwiftUI

/// Keep the thumb clusters on either side of the actual fold, including asymmetric windows.
struct KeySpace: Equatable {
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
