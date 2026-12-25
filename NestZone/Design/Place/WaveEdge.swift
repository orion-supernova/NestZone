import SwiftUI

/// The one paper edge in the app: a still wave along the top of a page, drawn
/// in the page's own colour over whatever stands behind it.
public struct WaveEdge: Shape {
    public static let depth: CGFloat = 12

    public init() {}

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        // Two and a half waves across, whatever the width.
        let half = rect.width / 5
        let mid = rect.minY + Self.depth / 2
        path.move(to: CGPoint(x: rect.minX, y: mid))
        for index in 0..<5 {
            let x = rect.minX + half * CGFloat(index)
            let lift: CGFloat = index.isMultiple(of: 2) ? -Self.depth * 0.62 : Self.depth * 0.62
            path.addCurve(
                to: CGPoint(x: x + half, y: mid),
                control1: CGPoint(x: x + half * 0.36, y: mid + lift),
                control2: CGPoint(x: x + half * 0.64, y: mid + lift)
            )
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
