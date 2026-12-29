import Combine
import Foundation

/// One writer per editor. A completion may acknowledge only the revision it wrote.
@MainActor
final class MobileDraft: ObservableObject {
    typealias Write = @MainActor (String) async throws -> Void
    private(set) var text: String
    private(set) var wordCount: Int
    @Published private(set) var status = "已打开"
    @Published private(set) var dirty = false
    private var revision = 0
    private var pending: Task<Void, Never>?
    private var writing: Task<Void, Never>?
    private var writingRevision: Int?

    init(_ initial: String) {
        text = initial
        wordCount = countWords(initial)
    }

    func changed(_ value: String, write: @escaping Write) {
        text = value
        wordCount = countWords(value)
        revision += 1
        dirty = true
        status = "未保存"
        pending?.cancel()
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1.2)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.save(write: write)
        }
    }
    @discardableResult
    func save(write: @escaping Write) -> Task<Void, Never>? {
        pending?.cancel()
        pending = nil
        guard dirty, writingRevision != revision else { return writing }
        status = "正在保存"
        writingRevision = revision
        let ticket = revision
        let task = Task { [previous = writing, text] in
            await previous?.value
            defer {
                if writingRevision == ticket {
                    writing = nil
                    writingRevision = nil
                }
            }
            do {
                try await write(text)
                guard revision == ticket else { return }
                dirty = false
                status = "已保存"
            } catch {
                if revision == ticket { status = "保存失败，请重试" }
            }
        }
        writing = task
        return task
    }
}
