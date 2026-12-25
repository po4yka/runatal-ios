//
//  CoastEngraving.swift
//  RunicQuotes
//
//  Created by Claude on 25.12.26.
//

import SwiftUI

/// The reader, the exported print and the widget use the same four plates.
/// Build the geometry once. Only the ink changes with the selected paper.
struct CoastEngraving: View {
    let palette: AppThemePalette
    private static let plates = CoastPlates()

    var body: some View {
        let plates = Self.plates
        let ink = self.palette.textPrimary
        let sun = self.palette.accent
        Canvas { context, size in
            context.scaleBy(x: size.width / 400, y: size.height / 147)
            context.fill(Path(ellipseIn: CGRect(x: 251, y: 42, width: 44, height: 44)), with: .color(sun))
            context.fill(plates.horizon, with: .color(ink.opacity(0.21)))
            context.fill(plates.ridge, with: .color(ink.opacity(0.46)))
            context.fill(plates.water, with: .color(ink.opacity(0.48)))
            context.fill(plates.reflection, with: .color(sun.opacity(0.58)))
            context.fill(plates.shore, with: .color(ink))
            context.fill(plates.cuts, with: .color(self.palette.background.opacity(0.68)))
        }
        .aspectRatio(400.0 / 147, contentMode: .fit)
        .clipped()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct CoastPlates {
    private typealias Point = (CGFloat, CGFloat)
    private var seed = 237
    private(set) var horizon = Path()
    private(set) var ridge = Path()
    private(set) var shore = Path()
    private(set) var cuts = Path()
    private(set) var water = Path()
    private(set) var reflection = Path()

    init() {
        self.horizon = self.outline([(0, 80), (84, 51), (112, 65), (135, 58), (151, 63), (188, 45), (201, 49), (213, 43), (259, 70), (290, 80), (321, 62), (335, 62), (380, 36), (400, 41), (400, 100), (0, 99)])
        self.ridge = self.outline([(0, 72), (56, 45), (97, 76), (123, 68), (142, 71), (152, 68), (182, 83), (209, 79), (248, 91), (294, 93), (326, 78), (369, 71), (400, 64), (400, 101), (0, 100)])
        for _ in 0 ..< 210 {
            let x = self.random(400)
            let y = 99 + self.random(46)
            let width = self.random(7 + (y - 98) * 0.58)
            var ripple = Path()
            ripple.move(to: CGPoint(x: x, y: y))
            ripple.addLine(to: CGPoint(x: x + width, y: y - self.random(0.8)))
            ripple.addLine(to: CGPoint(x: x + width * 0.28, y: y + self.random(0.9)))
            ripple.closeSubpath()
            if abs(x - 273) < self.random(21) { self.reflection.addPath(ripple) } else { self.water.addPath(ripple) }
        }
        self.bank([(0, 23), (19, 25), (27, 37), (49, 40), (55, 49), (76, 53), (94, 68), (124, 78), (139, 90), (183, 96), (201, 103), (0, 104)], count: 155)
        self.bank([(289, 112), (309, 104), (333, 97), (340, 87), (354, 86), (368, 70), (400, 61), (400, 116)], count: 75)
        self.bank([(0, 104), (31, 107), (50, 113), (78, 116), (91, 125), (122, 130), (140, 140), (183, 147), (0, 147)], count: 66)
        for _ in 0 ..< 105 {
            let x = self.random(146)
            self.pine(x: x, y: 40 + x * 0.42, height: 9 + self.random(26) * (1 - x / 165))
        }
        for _ in 0 ..< 42 {
            let x = self.random(94)
            self.pine(x: x, y: 117 + x * 0.22, height: 15 + self.random(47) * (1 - x / 108))
        }
        for ((x, y), w) in [((160, 18), 10), ((175, 27), 6), ((144, 29), 5), ((197, 17), 4)] as [(Point, CGFloat)] {
            self.shore.move(to: CGPoint(x: x - w, y: y - 2))
            self.shore.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - w * 0.45, y: y - 3))
            self.shore.addQuadCurve(to: CGPoint(x: x + w, y: y - w * 0.55), control: CGPoint(x: x + w * 0.28, y: y - w * 0.6))
            self.shore.addQuadCurve(to: CGPoint(x: x, y: y + w * 0.28), control: CGPoint(x: x + w * 0.4, y: y - w * 0.35))
            self.shore.closeSubpath()
        }
    }

    private mutating func random(_ limit: CGFloat) -> CGFloat {
        self.seed = self.seed * 16807 % 2_147_483_647
        return CGFloat(self.seed) / 2_147_483_647 * limit
    }

    private mutating func outline(_ points: [Point]) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: points[0].0, y: points[0].1))
        for ((x, y), (u, v)) in zip(points, points.dropFirst()) {
            let steps = Int(ceil(hypot(u - x, v - y) / 2.6))
            for step in 1 ... steps {
                let t = CGFloat(step) / CGFloat(steps)
                path.addLine(to: CGPoint(x: x + (u - x) * t + self.random(1.2), y: y + (v - y) * t + self.random(2.4) - 1.2))
            }
        }
        path.closeSubpath()
        return path
    }

    private mutating func bank(_ points: [Point], count: Int) {
        let shape = self.outline(points)
        self.shore.addPath(shape)
        guard let (start, _) = points.first, let (_, base) = points.last, let end = points.map(\.0).max() else { return }
        for _ in 0 ..< count {
            let x = start + self.random(end - start)
            guard let index = points.firstIndex(where: { $0.0 > x }), index > 0 else { continue }
            let (a, b) = points[index - 1]
            let (c, d) = points[index]
            let y = b + (d - b) * (x - a) / (c - a) + self.random(14) + 1
            let length = self.random(max(0, base - y)) * 0.9
            self.cuts.move(to: CGPoint(x: x, y: y))
            self.cuts.addLine(to: CGPoint(x: x + length * 0.36, y: y - length * 0.06))
            self.cuts.addLine(to: CGPoint(x: x + length * 0.05 + 0.9, y: y + 1))
            self.cuts.addLine(to: CGPoint(x: x + length * 0.33, y: y + length * 0.8))
            self.cuts.closeSubpath()
        }
    }

    private mutating func pine(x: CGFloat, y: CGFloat, height: CGFloat) {
        self.shore.move(to: CGPoint(x: x, y: y - height))
        for side in [CGFloat(1), -1] {
            for row in 1 ... 13 {
                let tier = CGFloat(side > 0 ? row : 14 - row)
                let width = height * (0.009 + self.random(0.005)) * tier * side
                let top = y - height + tier * height / 14
                self.shore.addLine(to: CGPoint(x: x + width, y: top))
                self.shore.addLine(to: CGPoint(x: x + width * 0.45, y: top - height * 0.03))
            }
        }
        self.shore.closeSubpath()
    }
}
