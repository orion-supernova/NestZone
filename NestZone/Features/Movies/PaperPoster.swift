import SwiftUI

/// A film poster cut from paper, for where there is no real one to show: six of
/// them, picked by number. Static paths in a space 370 by 590, filled to
/// whatever frame it is given.
struct PaperPoster: View {
    let index: Int

    var body: some View {
        let which = ((index % Self.count) + Self.count) % Self.count
        Canvas(rendersAsynchronously: true) { context, size in
            let scale = max(size.width / 370, size.height / 590)
            context.translateBy(x: (size.width - 370 * scale) / 2, y: (size.height - 590 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            Self.draw(context, which)
        }
        .accessibilityHidden(true)
    }

    static let count = 6

    private static func ink(_ hex: UInt32) -> GraphicsContext.Shading {
        .color(color(hex))
    }

    private static func color(_ hex: UInt32) -> Color {
        Color(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    private static let dawn = Gradient(colors: [color(0xE9562F), color(0xF6B98B)])
    private static let sea = Gradient(colors: [color(0x06121F), color(0x1E5468)])
    private static let moonGlow = Gradient(colors: [color(0xF7E8D0), color(0xC9A98B)])

    private static func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    private static func shape(_ points: [(Double, Double)]) -> Path {
        Path { p in
            p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            p.closeSubpath()
        }
    }

    private static func draw(_ c: GraphicsContext, _ which: Int) {
        let all = Path(CGRect(x: 0, y: 0, width: 370, height: 590))
        switch which {
        case 0:
            // Mountains at dawn, someone small on the way up.
            c.fill(all, with: .linearGradient(dawn, startPoint: .zero, endPoint: CGPoint(x: 0, y: 590)))
            c.fill(circle(236, 170, 78), with: ink(0xFFE9CF))
            c.fill(shape([(0, 330), (70, 240), (116, 290), (190, 170), (252, 274), (292, 236), (370, 332), (370, 590), (0, 590)]), with: ink(0x8C3B45))
            c.fill(shape([(190, 170), (252, 274), (222, 284), (200, 254), (180, 288), (156, 266)]), with: ink(0xF7D9C4))
            c.fill(shape([(0, 400), (90, 330), (160, 390), (240, 340), (370, 430), (370, 590), (0, 590)]), with: ink(0x4E2740))
            c.fill(Path { p in
                p.move(to: CGPoint(x: 0, y: 470))
                p.addQuadCurve(to: CGPoint(x: 200, y: 460), control: CGPoint(x: 120, y: 424))
                p.addQuadCurve(to: CGPoint(x: 370, y: 448), control: CGPoint(x: 280, y: 496))
                p.addLine(to: CGPoint(x: 370, y: 590))
                p.addLine(to: CGPoint(x: 0, y: 590))
                p.closeSubpath()
            }, with: ink(0xF3E4DA))
            c.fill(shape([(186, 424), (191, 410), (196, 424), (196, 446), (186, 446)]), with: ink(0x1E1020))
            c.fill(circle(191, 406, 5), with: ink(0x1E1020))
        case 1:
            // The night ferry.
            c.fill(all, with: .linearGradient(sea, startPoint: .zero, endPoint: CGPoint(x: 0, y: 590)))
            c.fill(circle(96, 112, 34), with: ink(0xF4E7C3))
            c.fill(Path(CGRect(x: 0, y: 300, width: 370, height: 290)), with: ink(0x0A2433))
            c.fill(shape([(74, 250), (296, 250), (274, 306), (96, 306)]), with: ink(0x0A1119))
            c.fill(Path(CGRect(x: 96, y: 214, width: 176, height: 36)), with: ink(0xE9E4D6))
            c.fill(Path(CGRect(x: 128, y: 186, width: 108, height: 28)), with: ink(0xE9E4D6))
            c.fill(Path(CGRect(x: 168, y: 150, width: 26, height: 36)), with: ink(0xD6432F))
            for x in stride(from: 108.0, through: 238, by: 26) {
                c.fill(Path(CGRect(x: x, y: 224, width: 16, height: 14)), with: ink(0xFFC75A))
            }
            for (x, y, w) in [(112.0, 326.0, 22.0), (146, 340, 40), (200, 326, 34), (126, 362, 30), (176, 372, 52), (150, 398, 26)] {
                c.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: 5), cornerRadius: 2.5), with: ink(0xFFC75A))
            }
        case 2:
            // Two heads at an arched window.
            c.fill(all, with: ink(0x1D2B4F))
            c.fill(Path(roundedRect: CGRect(x: 44, y: 60, width: 282, height: 400), cornerRadius: 141), with: ink(0xF1C9B4))
            c.fill(shape([(44, 330), (124, 270), (194, 296), (326, 266), (326, 460), (44, 460)]), with: ink(0xE08A72))
            c.fill(circle(236, 190, 46), with: ink(0xFFF3DF))
            c.fill(shape([(44, 380), (134, 340), (214, 374), (326, 364), (326, 460), (44, 460)]), with: ink(0xA9505A))
            c.fill(Path(CGRect(x: 179, y: 60, width: 12, height: 400)), with: ink(0x1D2B4F))
            c.fill(Path(CGRect(x: 44, y: 256, width: 282, height: 12)), with: ink(0x1D2B4F))
            c.fill(Path(roundedRect: CGRect(x: 96, y: 384, width: 80, height: 220), cornerRadius: 40), with: ink(0x0D1530))
            c.fill(Path(roundedRect: CGRect(x: 194, y: 408, width: 72, height: 200), cornerRadius: 36), with: ink(0x0D1530))
            c.fill(circle(136, 352, 30), with: ink(0x0D1530))
            c.fill(circle(230, 380, 28), with: ink(0x0D1530))
        case 3:
            // A second moon.
            c.fill(all, with: ink(0x14131A))
            c.fill(
                circle(214, 236, 150),
                with: .linearGradient(moonGlow, startPoint: CGPoint(x: 64, y: 86), endPoint: CGPoint(x: 364, y: 386))
            )
            for (x, y, r) in [(160.0, 190.0, 22.0), (206, 270, 34), (150, 290, 12)] { c.fill(circle(x, y, r), with: ink(0xD6BA9C)) }
            c.fill(circle(84, 112, 38), with: ink(0xD8452E))
            c.fill(shape([(0, 470), (120, 444), (230, 466), (370, 432), (370, 590), (0, 590)]), with: ink(0x2B2833))
            c.fill(Path(roundedRect: CGRect(x: 176, y: 418, width: 20, height: 40), cornerRadius: 10), with: ink(0xF7E8D0))
            for (x, y) in [(40.0, 220.0), (320, 60), (30, 360), (340, 400), (180, 40)] { c.fill(circle(x, y, 2.5), with: ink(0xFFFFFF)) }
        case 4:
            // The signal.
            c.fill(all, with: ink(0xE3B23C))
            for r in [36.0, 72, 110, 150, 192] { c.stroke(circle(185, 190, r), with: ink(0x1C2A2E), lineWidth: 10) }
            c.fill(Path { p in
                p.move(to: CGPoint(x: 0, y: 420))
                p.addQuadCurve(to: CGPoint(x: 185, y: 398), control: CGPoint(x: 90, y: 380))
                p.addQuadCurve(to: CGPoint(x: 370, y: 384), control: CGPoint(x: 280, y: 416))
                p.addLine(to: CGPoint(x: 370, y: 590))
                p.addLine(to: CGPoint(x: 0, y: 590))
                p.closeSubpath()
            }, with: ink(0x1C2A2E))
            c.fill(shape([(185, 190), (133, 420), (237, 420)]), with: ink(0xE3B23C))
            c.stroke(Path { p in
                for x in [139.0, 231] { p.move(to: CGPoint(x: 185, y: 190)); p.addLine(to: CGPoint(x: x, y: 414)) }
                p.move(to: CGPoint(x: 166, y: 280)); p.addLine(to: CGPoint(x: 212, y: 320))
                p.move(to: CGPoint(x: 204, y: 280)); p.addLine(to: CGPoint(x: 158, y: 320))
            }, with: ink(0x1C2A2E), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            c.fill(circle(185, 190, 14), with: ink(0xC83F2B))
        default:
            // Tangerine summer.
            c.fill(all, with: ink(0x2AA5A0))
            c.fill(Path { p in
                p.move(to: .zero)
                p.addLine(to: CGPoint(x: 370, y: 0))
                p.addLine(to: CGPoint(x: 370, y: 180))
                p.addQuadCurve(to: CGPoint(x: 0, y: 180), control: CGPoint(x: 185, y: 340))
                p.closeSubpath()
            }, with: ink(0xF9E3B4))
            c.fill(circle(185, 250, 128), with: ink(0xF27B21))
            c.fill(circle(185, 250, 108), with: ink(0xFFD9A0))
            let slice = Path { p in
                p.move(to: CGPoint(x: 0, y: -6))
                p.addLine(to: CGPoint(x: -20, y: -96))
                p.addQuadCurve(to: CGPoint(x: 20, y: -96), control: CGPoint(x: 0, y: -108))
                p.closeSubpath()
            }
            for index in 0..<8 {
                var copy = c
                copy.translateBy(x: 185, y: 250)
                copy.rotate(by: .degrees(Double(index) * 45))
                copy.fill(slice, with: ink(0xF79A3E))
            }
            c.fill(Path { p in
                p.move(to: CGPoint(x: 0, y: 440))
                for x in stride(from: 0.0, to: 370, by: 92) {
                    p.addQuadCurve(to: CGPoint(x: x + 92, y: 440), control: CGPoint(x: x + 46, y: 416))
                }
                p.addLine(to: CGPoint(x: 370, y: 590))
                p.addLine(to: CGPoint(x: 0, y: 590))
                p.closeSubpath()
            }, with: ink(0x14706F))
        }
    }
}
