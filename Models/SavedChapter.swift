
import Foundation
import SwiftData

@Model
final class SavedChapter {
    @Attribute(.unique) var id: UUID
    var urlString: String
    var title: String
    var text: String
    var nextURLString: String?
    var orderIndex: Int
    var createdAt: Date
    var lastReadChunkIndex: Int?
    var novel: SavedNovel?

    init(
        urlString: String,
        title: String,
        text: String = "",
        nextURLString: String? = nil,
        orderIndex: Int = 0,
        novel: SavedNovel? = nil
    ) {
        self.id = UUID()
        self.urlString = urlString
        self.title = title
        self.text = ""
        self.nextURLString = nextURLString
        self.orderIndex = orderIndex
        self.createdAt = .now
        self.lastReadChunkIndex = 0
        self.novel = novel
    }
}
