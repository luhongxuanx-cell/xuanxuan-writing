import SwiftUI

struct AppError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

func parseFrontmatter(_ markdown: String) -> (meta: ChapterMeta, body: String) {
    let document = ChapterDocument(markdown)
    var meta = ChapterMeta()
    meta.rawHeader = document.header
    for line in document.header.components(separatedBy: "\n") {
        guard let (key, value) = ChapterDocument.field(line) else { continue }
        switch key {
        case "title": meta.title = ChapterDocument.title(value)
        case "chapter": meta.chapter = Int(value) ?? 0
        case "status": meta.status = value
        case "target_words": meta.targetWords = Int(value) ?? 0
        case "published": meta.published = value == "true"
        case "publish_at": meta.publishAt = value
        case "draft_completed_at": meta.draftCompletedAt = value
        case "published_at": meta.publishedAt = value
        default: break
        }
    }
    if meta.status == "published" { meta.published = true }
    return (meta, document.body)
}

func deriveFromFilename(_ fileName: String) -> (chapter: Int, title: String) {
    let pattern = #"^第(\d+)章-(.+)\.md$"#
    if let regex = try? NSRegularExpression(pattern: pattern),
       let match = regex.firstMatch(in: fileName, range: NSRange(fileName.startIndex..., in: fileName)),
       let chapterRange = Range(match.range(at: 1), in: fileName),
       let titleRange = Range(match.range(at: 2), in: fileName) {
        return (Int(fileName[chapterRange]) ?? 0, String(fileName[titleRange]))
    }
    return (0, fileName.replacingOccurrences(of: ".md", with: ""))
}

func formatParagraphs(_ text: String) -> String {
    let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\u{3000}", with: " ").components(separatedBy: "\n").map { $0.trimmed }
        .joined(separator: "\n")
    let blocks = normalized.components(separatedBy: "\n\n").flatMap { splitBlock($0) }
    return blocks.map { $0.trimmed }.filter { !$0.isEmpty }.joined(separator: "\n\n")
}

func splitBlock(_ block: String) -> [String] {
    let lines = block.components(separatedBy: "\n").map { $0.trimmed }.filter { !$0.isEmpty }
    if lines.count > 1 { return lines }
    let text = block.trimmed
    if text.count <= 90 { return [text] }
    var pieces: [String] = []
    var buffer = ""
    for char in text {
        buffer.append(char)
        if "。！？；".contains(char), buffer.count >= 42 {
            pieces.append(buffer)
            buffer = ""
        }
    }
    if !buffer.trimmed.isEmpty { pieces.append(buffer) }
    return pieces.isEmpty ? [text] : pieces
}

func readingParagraphs(_ text: String) -> [String] {
    text.components(separatedBy: .newlines).map(\.trimmed).filter { !$0.isEmpty }
}

func editorStats(for text: String, selectedRange: NSRange) -> EditorStats {
    let source = text as NSString
    guard source.length > 0 else { return EditorStats() }
    let selection = clampedRange(selectedRange, length: source.length)
    let cursor = min(selection.location, source.length - 1)
    let paragraph = source.paragraphRange(for: NSRange(location: cursor, length: 0))
    return EditorStats(
        totalWords: countWords(text),
        paragraphWords: countWords(source.substring(with: paragraph)),
        selectedWords: countWords(source.substring(with: selection))
    )
}

func clampedRange(_ range: NSRange, length: Int) -> NSRange {
    let location = min(max(range.location, 0), length)
    let upper = min(max(range.location + range.length, location), length)
    return NSRange(location: location, length: upper - location)
}

func rangesForFind(_ needle: String, in text: String, selectedRange: NSRange? = nil,
                   options: FindReplaceOptions) -> [NSRange] {
    guard !needle.isEmpty else { return [] }
    let nsText = text as NSString
    // Only nil means the whole document. An empty selection has no matches.
    let searchRange = selectedRange.map { clampedRange($0, length: nsText.length) }
        ?? NSRange(location: 0, length: nsText.length)
    let compareOptions: NSString.CompareOptions = options.caseSensitive ? [] : .caseInsensitive
    var result: [NSRange] = []
    var nextLocation = searchRange.location
    let endLocation = searchRange.location + searchRange.length
    while nextLocation < endLocation {
        let range = NSRange(location: nextLocation, length: endLocation - nextLocation)
        let found = nsText.range(of: needle, options: compareOptions, range: range)
        if found.location == NSNotFound { break }
        if !options.wholeWord || isWholeWordRange(found, in: nsText) { result.append(found) }
        nextLocation = max(found.location + max(found.length, 1), nextLocation + 1)
    }
    return result
}

func isWholeWordRange(_ range: NSRange, in text: NSString) -> Bool {
    func isWord(_ index: Int) -> Bool {
        guard index >= 0, index < text.length,
              let scalar = text.substring(with: NSRange(location: index, length: 1)).unicodeScalars.first else { return false }
        return scalar == "_" || CharacterSet.alphanumerics.contains(scalar)
    }
    return !isWord(range.location - 1) && !isWord(NSMaxRange(range))
}

func slugify(_ text: String) -> String {
    let cleaned = text.lowercased().map { char -> Character in
        if char.isLetter || char.isNumber || String(char).range(of: #"\p{Han}"#, options: .regularExpression) != nil {
            return char
        }
        return "-"
    }
    return String(cleaned).split(separator: "-").joined(separator: "-")
}

func sanitizedName(_ text: String) -> String {
    let forbidden = CharacterSet(charactersIn: "/:\\?%*\"<>|")
    return text.components(separatedBy: forbidden).joined(separator: "-")
}

func safeFileName(_ text: String) -> String {
    let parts = sanitizedName(text)
    return parts.trimmed.isEmpty ? "新作品" : parts
}

func uniqueId(base: String, existing: [String]) -> String {
    var candidate = base.isEmpty ? "project" : base
    var index = 2
    let set = Set(existing)
    while set.contains(candidate) {
        candidate = "\(base)-\(index)"
        index += 1
    }
    return candidate
}

func categoryOrder(_ category: String) -> Int {
    relatedCategories.firstIndex(of: category) ?? relatedCategories.count
}

func isoNow() -> String { ISO8601DateFormatter().string(from: Date()) }
func formattedNow(_ format: String) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = format
    return formatter.string(from: Date())
}

func showAlert(_ title: String, _ message: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    alert.alertStyle = .warning
    alert.runModal()
}
