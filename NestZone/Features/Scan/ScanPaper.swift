import SwiftUI

/// The scanner's own colours: a plum room for the camera, the same in light
/// and dark, because it is a camera.
enum ScanPaper {
    static let ink = Color(hex: "2A1730")
    static let raised = Color(hex: "4A2F4F")
    static let yellow = Color(hex: "F7D774")
    static let wood = Color(hex: "7A4A35")
    static let woodLine = Color(hex: "693D2B")
    static let sheet = Color(hex: "FFF8EA")
    static let shutter = Color(hex: "C93F29")

    static let honey = Palette.adaptive("F2B632", "5A4210", "FFD36B", "3D2C08")
    static let onHoney = Palette.adaptive("2A1730", "FFF3D6", "1A0D1F", "FFFFFF")
    /// Behind the typed fields on the honey card.
    static let field = Palette.adaptive("FFFFFFA8", "00000047", "FFFFFFD9", "00000070")

    static let sweep = LinearGradient(
        colors: [yellow.opacity(0), yellow.opacity(0.55), yellow.opacity(0)],
        startPoint: .top, endPoint: .bottom
    )

    /// The four corner marks of the frame.
    struct Corners: Shape {
        func path(in rect: CGRect) -> Path {
            let r = rect.insetBy(dx: 18, dy: 18)
            let arm: CGFloat = 36
            let round: CGFloat = 14
            var p = Path()
            for (x, y, dx, dy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1.0, 1.0), (r.minX, r.maxY, 1.0, -1.0), (r.maxX, r.maxY, -1.0, -1.0)] {
                p.move(to: CGPoint(x: x, y: y + dy * arm))
                p.addLine(to: CGPoint(x: x, y: y + dy * round))
                p.addQuadCurve(to: CGPoint(x: x + dx * round, y: y), control: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x + dx * arm, y: y))
            }
            return p
        }
    }
}

/// A little paper receipt: on the scan card, and standing in for the camera
/// where there is none.
struct PaperSlip: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let teeth = 6
        let step = rect.width / CGFloat(teeth)
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + 6))
        for index in 0..<teeth {
            let x = rect.minX + CGFloat(index) * step
            p.addLine(to: CGPoint(x: x + step / 2, y: rect.minY))
            p.addLine(to: CGPoint(x: x + step, y: rect.minY + 6))
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 6))
        for index in 0..<teeth {
            let x = rect.maxX - CGFloat(index) * step
            p.addLine(to: CGPoint(x: x - step / 2, y: rect.maxY))
            p.addLine(to: CGPoint(x: x - step, y: rect.maxY - 6))
        }
        p.closeSubpath()
        return p
    }
}
