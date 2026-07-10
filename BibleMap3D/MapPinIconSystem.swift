//
//  MapPinIconSystem.swift
//  BibleMap3D
//
//  Lightweight SVG-path renderer for map pin glyphs.
//

import SwiftUI

// MARK: - Icon Kinds

enum MapPinIconKind: String, CaseIterable {
    case cross
    case crown
    case scroll
    case flame
    case question
    case star

    var accessibilityLabel: String {
        switch self {
        case .cross: return "New Testament event"
        case .crown: return "Royal city"
        case .scroll: return "Old Testament site"
        case .flame: return "Prophetic event"
        case .question: return "Debated site"
        case .star: return "Highlighted site"
        }
    }
}

// MARK: - SVG Asset

struct MapPinSVGIcon {
    let viewBox: CGRect
    let paths: [String]

    func paths(in size: CGSize) -> [Path] {
        let scaleX = size.width / viewBox.width
        let scaleY = size.height / viewBox.height
        return paths.map { SVGPathParser.path(from: $0, scaleX: scaleX, scaleY: scaleY, offset: .zero) }
    }
}

enum MapPinSVGAssets {
    static let cross = MapPinSVGIcon(
        viewBox: CGRect(x: 0, y: 0, width: 24, height: 24),
        paths: [
            "M12 3 L12 21 M8.5 8.5 L15.5 15.5 M15.5 8.5 L8.5 15.5"
        ]
    )

    static let crown = MapPinSVGIcon(
        viewBox: CGRect(x: 0, y: 0, width: 24, height: 24),
        paths: [
            "M4 17 L6 9 L10 13 L12 7 L14 13 L18 9 L20 17 Z",
            "M5 18 L19 18 L19 20 L5 20 Z"
        ]
    )

    static let scroll = MapPinSVGIcon(
        viewBox: CGRect(x: 0, y: 0, width: 24, height: 24),
        paths: [
            "M7 5 L17 5 Q19 5 19 7 L19 17 Q19 19 17 19 L7 19 Q5 19 5 17 L5 7 Q5 5 7 5 Z",
            "M8 9 L16 9 M8 12 L14 12 M8 15 L12 15"
        ]
    )

    static let flame = MapPinSVGIcon(
        viewBox: CGRect(x: 0, y: 0, width: 24, height: 24),
        paths: [
            "M12 3 C9 8 8 10 8 13 C8 16.3 10.2 19 12 19 C13.8 19 16 16.3 16 13 C16 10 15 8 12 3 Z",
            "M12 11 C11 13 11 14 12 15 C13 14 13 13 12 11 Z"
        ]
    )

    static let question = MapPinSVGIcon(
        viewBox: CGRect(x: 0, y: 0, width: 24, height: 24),
        paths: [
            "M9.5 9 C9.5 7.3 10.8 6 12.5 6 C14.2 6 15.5 7.3 15.5 9 C15.5 10.8 13.8 11.5 12.5 12.5 C11.5 13.3 11.5 14 11.5 15",
            "M11.5 18.5 L13.5 18.5"
        ]
    )

    static let star = MapPinSVGIcon(
        viewBox: CGRect(x: 0, y: 0, width: 24, height: 24),
        paths: [
            "M12 3 L14.2 9.2 L21 9.8 L15.8 14.2 L17.6 21 L12 17.4 L6.4 21 L8.2 14.2 L3 9.8 L9.8 9.2 Z"
        ]
    )

    static func asset(for kind: MapPinIconKind) -> MapPinSVGIcon {
        switch kind {
        case .cross: return cross
        case .crown: return crown
        case .scroll: return scroll
        case .flame: return flame
        case .question: return question
        case .star: return star
        }
    }
}

// MARK: - SVG Path Parser (M/L/H/V/C/Q/Z)

enum SVGPathParser {
    static func path(
        from d: String,
        scaleX: CGFloat,
        scaleY: CGFloat,
        offset: CGPoint
    ) -> Path {
        var path = Path()
        var current = CGPoint.zero
        var start = CGPoint.zero
        var index = d.startIndex

        func readNumber() -> CGFloat? {
            skipWhitespace()
            guard index < d.endIndex else { return nil }
            let startIdx = index
            if d[index] == "-" || d[index] == "+" { index = d.index(after: index) }
            while index < d.endIndex, d[index].isNumber || d[index] == "." {
                index = d.index(after: index)
            }
            guard startIdx != index else { return nil }
            return CGFloat(Double(d[startIdx..<index])!)
        }

        func skipWhitespace() {
            while index < d.endIndex, d[index] == " " || d[index] == "," {
                index = d.index(after: index)
            }
        }

        func map(_ point: CGPoint) -> CGPoint {
            CGPoint(
                x: offset.x + point.x * scaleX,
                y: offset.y + point.y * scaleY
            )
        }

        while index < d.endIndex {
            skipWhitespace()
            guard index < d.endIndex else { break }
            let command = d[index]
            index = d.index(after: index)

            switch command {
            case "M":
                guard let x = readNumber(), let y = readNumber() else { return path }
                current = map(CGPoint(x: x, y: y))
                start = current
                path.move(to: current)
                while let lx = readNumber(), let ly = readNumber() {
                    current = map(CGPoint(x: lx, y: ly))
                    path.addLine(to: current)
                }
            case "L":
                while let x = readNumber(), let y = readNumber() {
                    current = map(CGPoint(x: x, y: y))
                    path.addLine(to: current)
                }
            case "H":
                while let x = readNumber() {
                    current = map(CGPoint(x: x, y: current.y / scaleY))
                    path.addLine(to: current)
                }
            case "V":
                while let y = readNumber() {
                    current = map(CGPoint(x: current.x / scaleX, y: y))
                    path.addLine(to: current)
                }
            case "C":
                while let x1 = readNumber(), let y1 = readNumber(),
                      let x2 = readNumber(), let y2 = readNumber(),
                      let x = readNumber(), let y = readNumber() {
                    let c1 = map(CGPoint(x: x1, y: y1))
                    let c2 = map(CGPoint(x: x2, y: y2))
                    current = map(CGPoint(x: x, y: y))
                    path.addCurve(to: current, control1: c1, control2: c2)
                }
            case "Q":
                while let x1 = readNumber(), let y1 = readNumber(),
                      let x = readNumber(), let y = readNumber() {
                    let c = map(CGPoint(x: x1, y: y1))
                    current = map(CGPoint(x: x, y: y))
                    path.addQuadCurve(to: current, control: c)
                }
            case "Z", "z":
                path.closeSubpath()
                current = start
            default:
                continue
            }
        }

        return path
    }
}

// MARK: - SwiftUI View

struct MapPinIconView: View {
    let kind: MapPinIconKind
    var size: CGFloat = 16
    var strokeWidth: CGFloat = 1.6

    private var asset: MapPinSVGIcon { MapPinSVGAssets.asset(for: kind) }

    var body: some View {
        let iconSize = CGSize(width: size, height: size)
        ZStack {
            ForEach(Array(asset.paths(in: iconSize).enumerated()), id: \.offset) { _, path in
                path
                    .stroke(
                        Color.white,
                        style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round)
                    )
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(kind.accessibilityLabel)
    }
}

// MARK: - Location Classification

extension BiblicalLocation {
    private static let newTestamentBooks: Set<String> = [
        "Matthew", "Mark", "Luke", "John", "Acts", "Romans",
        "1 Corinthians", "2 Corinthians", "Galatians", "Ephesians",
        "Philippians", "Colossians", "1 Thessalonians", "2 Thessalonians",
        "1 Timothy", "2 Timothy", "Titus", "Philemon", "Hebrews",
        "James", "1 Peter", "2 Peter", "1 John", "2 John", "3 John",
        "Jude", "Revelation"
    ]

    private static let propheticBooks: Set<String> = [
        "Isaiah", "Jeremiah", "Lamentations", "Ezekiel", "Daniel",
        "Hosea", "Joel", "Amos", "Obadiah", "Jonah", "Micah",
        "Nahum", "Habakkuk", "Zephaniah", "Haggai", "Zechariah", "Malachi"
    ]

    private static let royalCityTokens: [String] = [
        "jerusalem", "bethlehem", "hebron", "samaria", "shiloh", "zion",
        "jericho", "megiddo", "babylon", "rome", "caesarea", "capernaum",
        "nazareth", "antioch", "ephesus", "corinth", "damascus", "philippi",
        "thessalonica", "samuel", "david", "solomon", "king"
    ]

    var mapPinIconKind: MapPinIconKind {
        if isDebated == true || siteConfidence == .debated {
            return .question
        }

        let haystack = "\(name) \(localizedName)".lowercased()
        if Self.royalCityTokens.contains(where: { haystack.contains($0) }) {
            return .crown
        }

        let books = Set(scriptureReferences.map(\.book))
        if !books.isDisjoint(with: Self.newTestamentBooks) {
            return .cross
        }
        if !books.isDisjoint(with: Self.propheticBooks) {
            return .flame
        }
        if siteConfidence == .alternative {
            return .question
        }
        return .scroll
    }
}
