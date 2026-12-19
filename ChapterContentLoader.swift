
import Foundation

struct LoadedChapterContent {
    let url: URL
    let article: ExtractedArticle
}

enum ChapterContentLoader {
    static func load(
        from url: URL,
        wtrLabCookie: String
    ) async throws -> LoadedChapterContent {
        if WTRLabExtractor.supports(url) {
            let cookie = wtrLabCookie.trimmingCharacters(in: .whitespacesAndNewlines)

            guard !cookie.isEmpty else {
                throw WTRLabError.missingCookie
            }

            let article = try await WTRLabExtractor().extract(
                from: url,
                cookie: cookie
            )

            return LoadedChapterContent(
                url: url,
                article: article
            )
        }

        let page = try await WebPageLoader().loadPage(
            from: url.absoluteString
        )

        let article = try await Task.detached(priority: .userInitiated) {
            try ArticleExtractor.extract(
                from: page.html,
                pageURL: page.url
            )
        }.value

        return LoadedChapterContent(
            url: page.url,
            article: article
        )
    }
}
