import SwiftUI
import UIKit

private func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }

struct MobileTheme: Identifiable, Equatable {
    let id, name: String
    let shell, panel, paper, subtlePaper, line: Color
    let text, secondaryText, mutedText, accent, button: Color
    static let all: [MobileTheme] = [
        .init(id: "plain", name: "素笺", shell: rgb(0.97, 0.96, 0.93), panel: rgb(1.00, 0.99, 0.96),
              paper: .white, subtlePaper: rgb(0.98, 0.96, 0.91), line: rgb(0.78, 0.73, 0.64).opacity(0.42),
              text: rgb(0.12, 0.11, 0.09), secondaryText: rgb(0.44, 0.39, 0.32),
              mutedText: rgb(0.62, 0.57, 0.48), accent: rgb(0.17, 0.47, 0.48),
              button: rgb(1.00, 0.99, 0.96)),
        .init(id: "apricot", name: "杏笺", shell: rgb(0.98, 0.93, 0.80), panel: rgb(1.00, 0.96, 0.86),
              paper: rgb(1.00, 0.95, 0.82), subtlePaper: rgb(0.96, 0.88, 0.70),
              line: rgb(0.72, 0.56, 0.34).opacity(0.34), text: rgb(0.16, 0.11, 0.07),
              secondaryText: rgb(0.48, 0.34, 0.22), mutedText: rgb(0.64, 0.49, 0.33),
              accent: rgb(0.62, 0.34, 0.12), button: rgb(1.00, 0.96, 0.86)),
        .init(id: "bamboo", name: "竹青", shell: rgb(0.89, 0.95, 0.90), panel: rgb(0.95, 0.98, 0.94),
              paper: rgb(0.96, 0.99, 0.95), subtlePaper: rgb(0.86, 0.93, 0.86),
              line: rgb(0.42, 0.62, 0.48).opacity(0.32), text: rgb(0.08, 0.16, 0.12),
              secondaryText: rgb(0.28, 0.45, 0.34), mutedText: rgb(0.46, 0.58, 0.48),
              accent: rgb(0.12, 0.45, 0.33), button: rgb(0.95, 0.98, 0.94)),
        .init(id: "night", name: "玄夜", shell: rgb(0.05, 0.06, 0.07), panel: rgb(0.11, 0.12, 0.14),
              paper: rgb(0.08, 0.08, 0.09), subtlePaper: rgb(0.15, 0.15, 0.17),
              line: Color.white.opacity(0.16), text: rgb(0.94, 0.93, 0.90),
              secondaryText: rgb(0.74, 0.75, 0.76), mutedText: rgb(0.55, 0.57, 0.60),
              accent: rgb(0.55, 0.76, 0.98), button: rgb(0.15, 0.16, 0.18)),
        .init(id: "sea", name: "藏海", shell: rgb(0.04, 0.10, 0.18), panel: rgb(0.08, 0.16, 0.27),
              paper: rgb(0.06, 0.12, 0.22), subtlePaper: rgb(0.10, 0.20, 0.32),
              line: rgb(0.62, 0.74, 0.88).opacity(0.20), text: rgb(0.94, 0.96, 0.98),
              secondaryText: rgb(0.70, 0.79, 0.88), mutedText: rgb(0.48, 0.60, 0.72),
              accent: rgb(0.55, 0.73, 0.96), button: rgb(0.10, 0.19, 0.31))
    ]
    static func byId(_ id: String) -> MobileTheme { all.first { $0.id == id } ?? all[0] }
}

func mobileTapFeedback() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
func mobileWritingFont(size: CGFloat, weight: Font.Weight = .regular) -> Font {
    .custom("Songti SC", size: size).weight(weight)
}

func mobileChapterLabel(_ chapter: MobileChapter) -> String {
    chapter.chapterNumber > 0 ? "第 \(chapter.chapterNumber) 章" : "章节"
}
