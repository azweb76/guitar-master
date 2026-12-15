import SwiftUI

/// Classic chord box: strings vertical (6th on the left, or mirrored for left-handed players),
/// frets horizontal, dots for fingers, ○ open, × muted.
struct ChordDiagramView: View {
    var shape: ChordShape
    var highlightStrings: Set<Int> = []
    var leftHanded = false
    var compact = false

    private var frets: [Int?] { leftHanded ? shape.frets.reversed() : shape.frets }
    private func stringIndex(_ column: Int) -> Int { leftHanded ? 5 - column : column }

    var body: some View {
        let played = shape.frets.compactMap { $0 }.filter { $0 > 0 }
        let lowest = played.min() ?? 1
        let base = (played.max() ?? 0) > 4 ? lowest : 1
        VStack(spacing: compact ? 2 : 6) {
            if !compact {
                Text(shape.name).font(DesignTokens.TypeStyle.bigNumber(28))
            }
            Canvas { ctx, size in
                let rows = 4
                let topPad: CGFloat = size.height * 0.14
                let w = size.width, h = size.height - topPad
                let colStep = w / 7, x0 = colStep
                let rowStep = h / CGFloat(rows)
                // Nut or position
                let nutRect = CGRect(x: x0, y: topPad - (base == 1 ? 3 : 1), width: colStep * 5, height: base == 1 ? 4 : 1)
                ctx.fill(Path(nutRect), with: .color(.primary))
                for r in 0...rows {
                    var p = Path(); p.move(to: CGPoint(x: x0, y: topPad + CGFloat(r) * rowStep)); p.addLine(to: CGPoint(x: x0 + colStep * 5, y: topPad + CGFloat(r) * rowStep))
                    ctx.stroke(p, with: .color(.secondary), lineWidth: 1)
                }
                for c in 0..<6 {
                    let x = x0 + CGFloat(c) * colStep
                    var p = Path(); p.move(to: CGPoint(x: x, y: topPad)); p.addLine(to: CGPoint(x: x, y: topPad + h))
                    let highlighted = highlightStrings.contains(stringIndex(c))
                    ctx.stroke(p, with: .color(highlighted ? DesignTokens.close : .secondary), lineWidth: highlighted ? 3 : 1 + CGFloat(5 - stringIndex(c)) * 0.25)
                    let markerY = topPad * 0.45
                    switch frets[c] {
                    case nil:
                        ctx.draw(Text("×").font(.caption2.bold()).foregroundStyle(.secondary), at: CGPoint(x: x, y: markerY))
                    case 0:
                        let r: CGFloat = compact ? 2.5 : 4
                        ctx.stroke(Path(ellipseIn: CGRect(x: x - r, y: markerY - r, width: r * 2, height: r * 2)), with: .color(.secondary), lineWidth: compact ? 1 : 1.2)
                    case let f?:
                        let row = CGFloat(f - base) + 0.5
                        let d = min(colStep, rowStep) * 0.62
                        ctx.fill(Path(ellipseIn: CGRect(x: x - d / 2, y: topPad + row * rowStep - d / 2, width: d, height: d)), with: .color(DesignTokens.accent))
                    }
                }
                if base > 1 {
                    ctx.draw(Text("\(base)fr").font(compact ? .system(size: 8) : .caption2).foregroundStyle(.secondary),
                             at: CGPoint(x: x0 + colStep * 5 + 3, y: topPad + rowStep / 2), anchor: .leading)
                }
            }
            .frame(width: compact ? 64 : 150, height: compact ? 72 : 170)
        }
        .frame(maxWidth: compact ? nil : .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let parts = shape.frets.enumerated().map { i, f -> String in
            let n = Fretboard.stringNumber(i)
            switch f {
            case nil: return "string \(n) muted"
            case 0: return "string \(n) open"
            case let f?: return "string \(n) fret \(f)"
            }
        }
        return "\(shape.name) chord: " + parts.joined(separator: ", ")
    }
}

/// A short stretch of neck (frets 0–5 by default) with one or more positions marked.
struct FretboardView: View {
    var marks: [FretPosition]
    var guitar: Guitar = .starter
    var frets: Int = 5
    var leftHanded = false
    var showNames = true

    var body: some View {
        Canvas { ctx, size in
            let strings = guitar.tuning.strings.count
            let labelW: CGFloat = 26
            let w = size.width - labelW, h = size.height
            let fretW = w / CGFloat(frets + 1)
            let rowH = h / CGFloat(strings)
            // Inlays at 3 and 5
            for f in [3, 5, 7, 9] where f <= frets {
                let x = labelW + fretW * (CGFloat(f) + 0.5)
                ctx.fill(Path(ellipseIn: CGRect(x: x - 4, y: h / 2 - 4, width: 8, height: 8)), with: .color(.secondary.opacity(0.25)))
            }
            for f in 0...frets {
                let x = labelW + fretW * CGFloat(f + 1)
                var p = Path(); p.move(to: CGPoint(x: x, y: rowH / 2)); p.addLine(to: CGPoint(x: x, y: h - rowH / 2))
                ctx.stroke(p, with: .color(.secondary.opacity(f == 0 ? 1 : 0.5)), lineWidth: f == 0 ? 4 : 1)
            }
            // Strings: thinnest at the top, like looking down at the guitar in your lap.
            for row in 0..<strings {
                let s = strings - 1 - row
                let y = rowH * (CGFloat(row) + 0.5)
                var p = Path(); p.move(to: CGPoint(x: labelW, y: y)); p.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(p, with: .color(.secondary), lineWidth: 0.8 + CGFloat(5 - s) * 0.3)
                if showNames {
                    ctx.draw(Text(Pitch.name(midi: guitar.tuning.strings[s], withOctave: false)).font(.caption2.weight(.semibold)).foregroundStyle(.secondary),
                             at: CGPoint(x: labelW / 2, y: y))
                }
                for mark in marks where mark.string == s {
                    let x = mark.fret == 0 ? labelW + fretW * 0.5 : labelW + fretW * (CGFloat(mark.fret) + 0.5)
                    let d = min(fretW, rowH) * 0.75
                    let rect = CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)
                    if mark.fret == 0 {
                        ctx.stroke(Path(ellipseIn: rect), with: .color(DesignTokens.accent), lineWidth: 3)
                    } else {
                        ctx.fill(Path(ellipseIn: rect), with: .color(DesignTokens.accent))
                        ctx.draw(Text("\(mark.fret)").font(.caption2.bold()).foregroundStyle(.white), at: CGPoint(x: x, y: y))
                    }
                }
            }
        }
        .scaleEffect(x: leftHanded ? -1 : 1, y: 1)
        .frame(height: 130)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(marks.map(\.label).joined(separator: "; "))
    }
}

/// Tab: six lines, numbers on them, thinnest string on top (the standard tab layout).
struct TabStaffView: View {
    struct Item: Hashable { var position: FretPosition; var isCurrent: Bool; var isDone: Bool }
    var items: [Item]
    var stringCount = 6

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .leading) {
                    VStack(spacing: 0) {
                        ForEach(0..<stringCount, id: \.self) { _ in
                            Rectangle().fill(.secondary.opacity(0.5)).frame(height: 1).frame(maxHeight: .infinity)
                        }
                    }
                    HStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                            VStack(spacing: 0) {
                                ForEach(0..<stringCount, id: \.self) { row in
                                    let s = stringCount - 1 - row
                                    Text(item.position.string == s ? "\(item.position.fret)" : " ")
                                        .font(.system(.callout, design: .monospaced).weight(item.isCurrent ? .bold : .regular))
                                        .foregroundStyle(item.isCurrent ? DesignTokens.accent : item.isDone ? .secondary : .primary)
                                        .padding(.horizontal, 2)
                                        .background(item.position.string == s ? DesignTokens.secondaryGroupedBackground : .clear)
                                        .frame(maxHeight: .infinity)
                                }
                            }
                            .frame(width: 30)
                            .id(i)
                        }
                    }
                    .padding(.horizontal, DesignTokens.spaceSM)
                }
                .frame(height: 120)
            }
            .onChange(of: items.firstIndex { $0.isCurrent }) { _, index in
                if let index { withAnimation { proxy.scrollTo(index, anchor: .center) } }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tab, \(items.count) notes")
    }
}
