
import Foundation
import SwiftData

@Model
final class SavedNovel {
    @Attribute(.unique) var id: UUID
    @Attribute(.unique) var canonicalURL: String
    var novelIdentifier: String?
    var title: String
    var sourceDomain: String
    var createdAt: Date
    var updatedAt: Date
    var lastOpenedAt: Date?
    var lastReadChapterURL: String?
    var lastReadChunkIndex: Int
    var totalListeningTime: TimeInterval?

    @Relationship(deleteRule: .cascade, inverse: \SavedChapter.novel)
    var chapters: [SavedChapter]

    init(
        title: String,
        canonicalURL: String,
        sourceDomain: String,
        novelIdentifier: String? = nil
    ) {
        self.id = UUID()
        self.canonicalURL = canonicalURL
        self.novelIdentifier = novelIdentifier
        self.title = title
        self.sourceDomain = sourceDomain
        self.createdAt = .now
        self.updatedAt = .now
        self.lastOpenedAt = nil
        self.lastReadChapterURL = nil
        self.lastReadChunkIndex = 0
        self.totalListeningTime = 0
        self.chapters = []
    }
}
