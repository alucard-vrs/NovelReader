
import Foundation
import SwiftData

@MainActor
final class LibraryStore {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func fetchNovels() throws -> [SavedNovel] {
        let descriptor = FetchDescriptor<SavedNovel>(
            sortBy: [SortDescriptor(\.lastOpenedAt, order: .reverse)]
        )

        return try context.fetch(descriptor)
    }

    func findNovel(canonicalURL: String) throws -> SavedNovel? {
        let normalizedURL = Self.normalizeURL(canonicalURL)

        var descriptor = FetchDescriptor<SavedNovel>(
            predicate: #Predicate {
                $0.canonicalURL == normalizedURL
            }
        )

        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func findNovel(novelIdentifier: String) throws -> SavedNovel? {
        var descriptor = FetchDescriptor<SavedNovel>(
            predicate: #Predicate {
                $0.novelIdentifier == novelIdentifier
            }
        )

        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func addNovel(
        title: String,
        url: URL,
        novelIdentifier: String? = nil
    ) throws -> SavedNovel {
        let normalizedIdentifier = novelIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let identifier = normalizedIdentifier?.isEmpty == false
            ? normalizedIdentifier
            : nil

        if let identifier,
           let existingNovel = try findNovel(novelIdentifier: identifier) {
            if !title.isEmpty {
                existingNovel.title = title
            }

            existingNovel.updatedAt = .now
            try context.save()
            return existingNovel
        }

        let canonicalURL = identifier ?? Self.normalizeURL(url.absoluteString)

        if let existingNovel = try findNovel(canonicalURL: canonicalURL) {
            existingNovel.novelIdentifier = identifier

            if !title.isEmpty {
                existingNovel.title = title
            }

            existingNovel.updatedAt = .now
            try context.save()
            return existingNovel
        }

        let novel = SavedNovel(
            title: title,
            canonicalURL: canonicalURL,
            sourceDomain: url.host ?? "Unknown",
            novelIdentifier: identifier
        )

        context.insert(novel)
        try context.save()

        return novel
    }

    func addChapter(
        to novel: SavedNovel,
        url: URL,
        title: String,
        text: String,
        nextURL: URL? = nil
    ) throws -> SavedChapter {
        if let existingChapter = novel.chapters.first(where: {
            Self.normalizeURL($0.urlString) == Self.normalizeURL(url.absoluteString)
        }) {
            existingChapter.title = title
            existingChapter.text = text
            existingChapter.nextURLString = nextURL?.absoluteString
            novel.updatedAt = .now
            try context.save()
            return existingChapter
        }

        let chapter = SavedChapter(
            urlString: url.absoluteString,
            title: title,
            text: text,
            nextURLString: nextURL?.absoluteString,
            orderIndex: novel.chapters.count,
            novel: novel
        )

        novel.chapters.append(chapter)
        novel.updatedAt = .now

        context.insert(chapter)
        try context.save()

        return chapter
    }

    func fetchChapters(for novel: SavedNovel) -> [SavedChapter] {
        novel.chapters.sorted {
            $0.orderIndex < $1.orderIndex
        }
    }

    func saveProgress(
        novel: SavedNovel,
        chapter: SavedChapter,
        chunkIndex: Int
    ) throws {
        novel.lastReadChapterURL = chapter.urlString
        novel.lastReadChunkIndex = max(0, chunkIndex)
        novel.lastOpenedAt = .now
        novel.updatedAt = .now

        try context.save()
    }

    func restoreLastChapter(for novel: SavedNovel) -> SavedChapter? {
        guard let lastReadURL = novel.lastReadChapterURL else {
            return nil
        }

        return novel.chapters.first {
            Self.normalizeURL($0.urlString) == Self.normalizeURL(lastReadURL)
        }
    }

    func deleteNovel(_ novel: SavedNovel) throws {
        context.delete(novel)
        try context.save()
    }

    func deleteChapter(_ chapter: SavedChapter) throws {
        if let novel = chapter.novel,
           novel.lastReadChapterURL == chapter.urlString {
            novel.lastReadChapterURL = nil
            novel.lastReadChunkIndex = 0
        }

        context.delete(chapter)
        try context.save()
    }

    private static func normalizeURL(_ value: String) -> String {
        guard var components = URLComponents(string: value) else {
            return value
        }

        components.fragment = nil
        components.host = components.host?.lowercased()

        if components.path.count > 1 && components.path.hasSuffix("/") {
            components.path.removeLast()
        }

        return components.string ?? value
    }
}
