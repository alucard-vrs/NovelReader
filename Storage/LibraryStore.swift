
import Foundation
import SwiftData

struct LibraryStore {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func fetchNovels() throws -> [SavedNovel] {
        let descriptor = FetchDescriptor<SavedNovel>(
            sortBy: [
                SortDescriptor(\.lastOpenedAt, order: .reverse),
                SortDescriptor(\.updatedAt, order: .reverse)
            ]
        )

        return try context.fetch(descriptor)
    }

    func findNovel(canonicalURL: String) throws -> SavedNovel? {
        let normalized = Self.normalizeURL(canonicalURL)

        let descriptor = FetchDescriptor<SavedNovel>(
            predicate: #Predicate {
                $0.canonicalURL == normalized
            }
        )

        return try context.fetch(descriptor).first
    }

    func findNovel(novelIdentifier: String) throws -> SavedNovel? {
        let identifier = novelIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)

        let descriptor = FetchDescriptor<SavedNovel>(
            predicate: #Predicate {
                $0.novelIdentifier == identifier
            }
        )

        return try context.fetch(descriptor).first
    }

    @discardableResult
    func addNovel(
        title: String,
        url: URL,
        novelIdentifier: String? = nil
    ) throws -> SavedNovel {
        let cleanedIdentifier = novelIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let identifier = cleanedIdentifier?.isEmpty == false
            ? cleanedIdentifier
            : nil

        let canonicalURL = identifier ?? Self.normalizeURL(url.absoluteString)

        if let identifier,
           let existing = try findNovel(novelIdentifier: identifier) {
            updateNovel(existing, title: title)
            return existing
        }

        if let existing = try findNovel(canonicalURL: canonicalURL) {
            if let identifier {
                existing.novelIdentifier = identifier
            }

            updateNovel(existing, title: title)
            return existing
        }

        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)

        let novel = SavedNovel(
            title: cleanedTitle.isEmpty ? "Untitled Novel" : cleanedTitle,
            canonicalURL: canonicalURL,
            sourceDomain: url.host?.replacingOccurrences(
                of: "www.",
                with: ""
            ) ?? "Unknown source",
            novelIdentifier: identifier
        )

        context.insert(novel)
        try context.save()
        
        return novel
    }

    @discardableResult
    func addChapter(
        to novel: SavedNovel,
        url: URL,
        title: String,
        text: String = "",
        nextURL: URL? = nil
    ) throws -> SavedChapter {
        let normalizedURL = Self.normalizeURL(url.absoluteString)
        let nextURLString = nextURL?.absoluteString

        if let existing = novel.chapters.first(where: {
            Self.normalizeURL($0.urlString) == normalizedURL
        }) {
            existing.title = title
            existing.text = ""
            existing.nextURLString = nextURLString

            existing.orderIndex = Self.extractChapterNumber(
                from: url.absoluteString,
                title: title
            ) ?? existing.orderIndex

            novel.updatedAt = .now

            try context.save()
            return existing
        }

        let chapterNumber = Self.extractChapterNumber(
            from: url.absoluteString,
            title: title
        )

        let chapter = SavedChapter(
            urlString: url.absoluteString,
            title: title,
            text: "",
            nextURLString: nextURLString,
            orderIndex: chapterNumber ?? (novel.chapters.count + 1),
            novel: novel
        )

        novel.chapters.append(chapter)
        novel.updatedAt = .now

        context.insert(chapter)
        try context.save()

        return chapter
    }

    func fetchChapters(for novel: SavedNovel) -> [SavedChapter] {
        for chapter in novel.chapters where !chapter.text.isEmpty {
            chapter.text = ""
        }

        try? context.save()

        return novel.chapters.sorted { first, second in
            let firstNumber = Self.extractChapterNumber(
                from: first.urlString,
                title: first.title
            )

            let secondNumber = Self.extractChapterNumber(
                from: second.urlString,
                title: second.title
            )

            switch (firstNumber, secondNumber) {
            case let (firstNumber?, secondNumber?):
                if firstNumber != secondNumber {
                    return firstNumber < secondNumber
                }

                return first.title.localizedStandardCompare(second.title) == .orderedAscending

            case (_?, nil):
                return true

            case (nil, _?):
                return false

            case (nil, nil):
                if first.orderIndex != second.orderIndex {
                    return first.orderIndex < second.orderIndex
                }

                return first.title.localizedStandardCompare(second.title) == .orderedAscending
            }
        }
    }

    func saveProgress(
        novel: SavedNovel,
        chapter: SavedChapter,
        chunkIndex: Int
    ) throws {
        let safeChunkIndex = max(0, chunkIndex)

        novel.lastReadChapterURL = chapter.urlString
        novel.lastReadChunkIndex = safeChunkIndex
        novel.lastOpenedAt = .now
        novel.updatedAt = .now

        chapter.lastReadChunkIndex = safeChunkIndex

        try context.save()
    }

    func restoreLastChapter(for novel: SavedNovel) -> SavedChapter? {
        guard let lastReadURL = novel.lastReadChapterURL else {
            return nil
        }

        let normalizedURL = Self.normalizeURL(lastReadURL)

        return novel.chapters.first {
            Self.normalizeURL($0.urlString) == normalizedURL
        }
    }

    func deleteNovel(_ novel: SavedNovel) throws {
        context.delete(novel)
        try context.save()
    }

    func deleteChapter(_ chapter: SavedChapter) throws {
        if let novel = chapter.novel,
           let lastReadURL = novel.lastReadChapterURL,
           Self.normalizeURL(lastReadURL) == Self.normalizeURL(chapter.urlString) {
            novel.lastReadChapterURL = nil
            novel.lastReadChunkIndex = 0
        }

        context.delete(chapter)
        try context.save()
    }

    private func updateNovel(_ novel: SavedNovel, title: String) {
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)

        if !cleanedTitle.isEmpty {
            novel.title = cleanedTitle
        }

        novel.updatedAt = .now
        novel.lastOpenedAt = .now

        try? context.save()
    }

    static func normalizeURL(_ value: String) -> String {
        guard var components = URLComponents(string: value) else {
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        components.fragment = nil
        components.host = components.host?.lowercased()

        if components.path.count > 1,
           components.path.hasSuffix("/") {
            components.path.removeLast()
        }

        return components.string ?? value
    }

    static func extractChapterNumber(
        from urlString: String,
        title: String
    ) -> Int? {
        let patterns = [
            #"(?i)chapter[-_ ]?(\d+)"#,
            #"(?i)chap[-_ ]?(\d+)"#,
            #"第(\d+)章"#,
            #"(?i)\bch[-. ]?(\d+)\b"#
        ]

        for source in [urlString, title] {
            for pattern in patterns {
                guard let range = source.range(
                    of: pattern,
                    options: .regularExpression
                ) else {
                    continue
                }

                let match = String(source[range])
                let digits = String(match.filter(\.isNumber))

                if let number = Int(digits) {
                    return number
                }
            }
        }

        return nil
    }
}
