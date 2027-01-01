import Carbon.HIToolbox
import CoreGraphics
import Foundation

enum KeyboardKey: Hashable {
    case key(CGKeyCode)
    case space, shift, control, option, command, backspace
    case language, voice, split, close, handle
}

enum KeyboardPart: Hashable {
    case whole, left, right
}

struct KeyboardLayout {
    struct Cell {
        let key: KeyboardKey
        let rect: CGRect
        let normal: String
        let shifted: String?

        func legend(shift: Bool, chinese: Bool) -> String {
            let value = shift ? (shifted ?? normal.uppercased()) : normal
            return chinese ? Self.punctuation[value] ?? value : value
        }

        private static let punctuation = [
            ",": "，", ".": "。", ";": "；", ":": "：", "!": "！", "?": "？",
            "(": "（", ")": "）", "[": "【", "]": "】", "<": "《", ">": "》",
            "\\": "、", "\"": "“", "'": "‘", "$": "￥", "^": "…"
        ]
    }

    let cells: [Cell]

    static func frames(in visibleFrame: CGRect, split: Bool) -> [KeyboardPart: CGRect] {
        let area = visibleFrame.insetBy(dx: 8, dy: 8)
        guard area.width > 0, area.height > 0 else { return [:] }
        let width = min(area.width, 1072)
        let height = floor(min(358, max(306, width * 0.35), visibleFrame.height * 0.47))
        if split {
            let half = floor(min(482, area.width * (area.width < 900 ? 0.47 : 0.44)))
            return [
                .left: CGRect(x: area.minX, y: area.minY, width: half, height: height),
                .right: CGRect(x: area.maxX - half, y: area.minY, width: half, height: height)
            ]
        }
        return [.whole: CGRect(x: area.midX - width / 2, y: area.minY, width: width, height: height)]
    }

    init(part: KeyboardPart, bounds: CGRect) {
        let compact = bounds.width < (part == .whole ? 820 : 410)
        let margin: CGFloat = compact ? 8 : 12
        let gap: CGFloat = bounds.width < 320 ? 3 : (compact || bounds.height < 275 ? 4 : 6)
        let area = bounds.insetBy(dx: margin, dy: margin)
        let headerHeight = min(40, floor(bounds.height * 0.125))
        let controlWidth = min(98, floor(area.width * (part == .whole ? 0.18 : 0.25)))
        let headerY = area.maxY - headerHeight
        let rowHeight = (area.height - headerHeight) / 5 - gap
        var cells = [Cell]()
        var edge = area.maxX
        func header(_ key: KeyboardKey, width: CGFloat) {
            let rect = CGRect(x: edge - width, y: headerY, width: width, height: headerHeight)
            cells.append(Cell(key: key, rect: rect, normal: "", shifted: nil))
            edge = rect.minX - gap
        }
        if part != .left {
            header(.close, width: min(52, controlWidth * 0.68))
            header(.split, width: controlWidth)
        }
        if part != .right {
            header(.voice, width: controlWidth)
            header(.language, width: min(80, controlWidth))
        }
        header(.handle, width: edge - area.minX)

        for (index, pair) in Self.rows.enumerated() {
            var row: [Cap]
            switch part {
            case .left: row = pair.left
            case .right: row = pair.right
            case .whole: row = pair.left + pair.right
            }
            if index == 4 {
                switch part {
                case .left: row.append(Cap(.space, 3.5))
                case .right: row.insert(Cap(.space, 3.5), at: 0)
                case .whole: row.insert(Cap(.space, 6.25), at: pair.left.count)
                }
            }
            let unit = (area.width + gap) / row.reduce(0) { $0 + $1.units }
            let y = area.minY + CGFloat(4 - index) * (rowHeight + gap)
            var x = area.minX
            for cap in row {
                let end = x + unit * cap.units
                let rect = CGRect(x: x.rounded(), y: y.rounded(), width: end.rounded() - x.rounded() - gap,
                                  height: (y + rowHeight).rounded() - y.rounded())
                cells.append(Cell(key: cap.key, rect: rect, normal: cap.normal, shifted: cap.shifted))
                x = end
            }
        }
        self.cells = cells
    }

    func cell(at point: CGPoint) -> Cell? {
        cells.first { $0.rect.contains(point) }
    }

    func key(at point: CGPoint) -> KeyboardKey? {
        cell(at: point)?.key
    }

    private struct Cap {
        let key: KeyboardKey
        let normal: String
        let shifted: String?
        let units: CGFloat

        init(_ key: KeyboardKey, _ units: CGFloat = 1) {
            self.key = key
            self.units = units
            normal = ""
            shifted = nil
        }

        init(_ code: Int, _ normal: String = "", _ shifted: String? = nil, units: CGFloat = 1) {
            key = .key(CGKeyCode(code))
            self.normal = normal
            self.shifted = shifted
            self.units = units
        }
    }

    private static let rows: [(left: [Cap], right: [Cap])] = [
        ([
            Cap(kVK_Escape, units: 1.12), Cap(kVK_ANSI_1, "1", "!"), Cap(kVK_ANSI_2, "2", "@"),
            Cap(kVK_ANSI_3, "3", "#"), Cap(kVK_ANSI_4, "4", "$"), Cap(kVK_ANSI_5, "5", "%")
        ], [
            Cap(kVK_ANSI_6, "6", "^"), Cap(kVK_ANSI_7, "7", "&"), Cap(kVK_ANSI_8, "8", "*"),
            Cap(kVK_ANSI_9, "9", "("), Cap(kVK_ANSI_0, "0", ")"), Cap(kVK_ANSI_Minus, "-", "_"),
            Cap(kVK_ANSI_Equal, "=", "+"), Cap(.backspace, 1.88)
        ]),
        ([
            Cap(kVK_Tab, units: 1.5), Cap(kVK_ANSI_Q, "q"), Cap(kVK_ANSI_W, "w"), Cap(kVK_ANSI_E, "e"),
            Cap(kVK_ANSI_R, "r"), Cap(kVK_ANSI_T, "t")
        ], [
            Cap(kVK_ANSI_Y, "y"), Cap(kVK_ANSI_U, "u"), Cap(kVK_ANSI_I, "i"), Cap(kVK_ANSI_O, "o"),
            Cap(kVK_ANSI_P, "p"), Cap(kVK_ANSI_LeftBracket, "[", "{"), Cap(kVK_ANSI_RightBracket, "]", "}"),
            Cap(kVK_ANSI_Backslash, "\\", "|", units: 1.5)
        ]),
        ([
            Cap(kVK_ANSI_Grave, "`", "~", units: 1.8), Cap(kVK_ANSI_A, "a"), Cap(kVK_ANSI_S, "s"),
            Cap(kVK_ANSI_D, "d"), Cap(kVK_ANSI_F, "f"), Cap(kVK_ANSI_G, "g")
        ], [
            Cap(kVK_ANSI_H, "h"), Cap(kVK_ANSI_J, "j"), Cap(kVK_ANSI_K, "k"), Cap(kVK_ANSI_L, "l"),
            Cap(kVK_ANSI_Semicolon, ";", ":"), Cap(kVK_ANSI_Quote, "'", "\""), Cap(kVK_Return, units: 2.2)
        ]),
        ([
            Cap(.shift, 2.25), Cap(kVK_ANSI_Z, "z"), Cap(kVK_ANSI_X, "x"), Cap(kVK_ANSI_C, "c"),
            Cap(kVK_ANSI_V, "v"), Cap(kVK_ANSI_B, "b")
        ], [
            Cap(kVK_ANSI_N, "n"), Cap(kVK_ANSI_M, "m"), Cap(kVK_ANSI_Comma, ",", "<"),
            Cap(kVK_ANSI_Period, ".", ">"), Cap(kVK_ANSI_Slash, "/", "?"), Cap(.shift, 2.75)
        ]),
        ([
            Cap(.control, 1.35), Cap(.option, 1.35), Cap(.command, 1.55)
        ], [
            Cap(kVK_LeftArrow, units: 1.125), Cap(kVK_DownArrow, units: 1.125),
            Cap(kVK_UpArrow, units: 1.125), Cap(kVK_RightArrow, units: 1.125)
        ])
    ]
}
