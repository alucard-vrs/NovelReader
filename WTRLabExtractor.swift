
import Foundation

struct WTRLabExtractor: Sendable {
    private let apiClient: WTRLabAPIClient

    init(apiClient: WTRLabAPIClient = WTRLabAPIClient()) {
        self.apiClient = apiClient
    }

    static func supports(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else {
            return false
        }

        return host == "wtr-lab.com" || host == "www.wtr-lab.com"
    }

    func extract(
        from url: URL,
        cookie: String
    ) async throws -> ExtractedArticle {
        guard let chapterNumber = chapterNumber(from: url) else {
            throw WTRLabError.chapterNumberNotFound
        }

        let rawID = try rawID(from: url)

        let response = try await apiClient.fetchChapter(
            rawID: rawID,
            chapterNumber: chapterNumber,
            cookie: cookie
        )

        let chapter = response.chapter
        let terms = chapter.glossaryData?.terms ?? []

        let lines = chapter.body.map { line in
            replaceTerms(in: line, terms: terms)
        }

        let text = lines
            .map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter {
                !$0.isEmpty
            }
            .joined(separator: "\n\n")

        guard !text.isEmpty else {
            throw WTRLabError.emptyBody
        }

        let title = replaceTerms(
            in: chapter.title,
            terms: terms
        )

        let novelTitle = await fetchNovelTitle(
            from: url,
            rawID: rawID
        )

        let nextURL = nextChapterURL(
            from: url,
            currentChapter: chapterNumber
        )

        return ExtractedArticle(
            title: title,
            text: text,
            nextURL: nextURL,
            novelTitle: novelTitle,
            novelIdentifier: "wtr-lab.com:\(rawID)"
        )
    }

    private func fetchNovelTitle(
        from chapterURL: URL,
        rawID: Int
    ) async -> String {
        let fallback = novelTitleFromSlug(
            chapterURL: chapterURL,
            rawID: rawID
        )

        guard var components = URLComponents(
            url: chapterURL,
            resolvingAgainstBaseURL: false
        ) else {
            return fallback
        }

        var pathComponents = components.path
            .split(separator: "/")
            .map(String.init)

        guard let chapterIndex = pathComponents.lastIndex(where: {
            $0.lowercased().hasPrefix("chapter-")
                || $0.lowercased().hasPrefix("chapter_")
        }) else {
            return fallback
        }

        pathComponents.removeSubrange(chapterIndex...)
        components.path = "/" + pathComponents.joined(separator: "/")
        components.query = nil
        components.fragment = nil

        guard let novelURL = components.url else {
            return fallback
        }

        do {
            var request = URLRequest(url: novelURL)
            request.timeoutInterval = 12
            request.setValue(
                "Mozilla/5.0",
                forHTTPHeaderField: "User-Agent"
            )

            let (data, response) = try await URLSession.shared.data(
                for: request
            )

            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode),
                  let html = String(data: data, encoding: .utf8) else {
                return fallback
            }

            let patterns = [
                #"<title[^>]*>(.*?)</title>"#,
                #"<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']+)["']"#,
                #"<meta[^>]+content=["']([^"']+)["'][^>]+property=["']og:title["']"#
            ]

            for pattern in patterns {
                guard let regex = try? NSRegularExpression(
                    pattern: pattern,
                    options: [.caseInsensitive, .dotMatchesLineSeparators]
                ) else {
                    continue
                }

                let range = NSRange(html.startIndex..., in: html)

                guard let match = regex.firstMatch(
                    in: html,
                    range: range
                ),
                let titleRange = Range(match.range(at: 1), in: html) else {
                    continue
                }

                let extractedTitle = decodeHTMLEntities(
                    String(html[titleRange])
                )

                let cleanedTitle = cleanNovelTitle(extractedTitle)

                if !cleanedTitle.isEmpty {
                    return cleanedTitle
                }
            }
        } catch {
            return fallback
        }

        return fallback
    }

    private func novelTitleFromSlug(
        chapterURL: URL,
        rawID: Int
    ) -> String {
        let components = chapterURL.path
            .split(separator: "/")
            .map(String.init)

        guard let novelIndex = components.firstIndex(of: "novel"),
              components.indices.contains(novelIndex + 2) else {
            return "WTR-LAB Novel \(rawID)"
        }

        let slug = components[novelIndex + 2]

        return slug
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .capitalized
    }

    private func cleanNovelTitle(_ value: String) -> String {
        var title = value.trimmingCharacters(in: .whitespacesAndNewlines)

        title = title.replacingOccurrences(
            of: #"^Read\s+"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )

        title = title.replacingOccurrences(
            of: #"\s*[-–—|]?\s*RAW English Translation\s*$"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )

        title = title.replacingOccurrences(
            of: #"\s*[-–—]\s*WTR-LAB\s*$"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )

        title = title.replacingOccurrences(
            of: #"\s+"#,
            with: " ",
            options: .regularExpression
        )

        return title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func decodeHTMLEntities(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func chapterNumber(from url: URL) -> Int? {
        let path = url.path

        let patterns = [
            #"chapter[-_](\d+)"#,
            #"/(\d+)/?$"#
        ]

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(
                pattern: pattern,
                options: [.caseInsensitive]
            ) else {
                continue
            }

            let range = NSRange(path.startIndex..., in: path)

            guard let match = regex.firstMatch(
                in: path,
                range: range
            ),
            let numberRange = Range(match.range(at: 1), in: path),
            let number = Int(path[numberRange]) else {
                continue
            }

            return number
        }

        return nil
    }

    private func rawID(from url: URL) throws -> Int {
        let path = url.path
        let pattern = #"/novel/(\d+)/"#

        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.caseInsensitive]
        ) else {
            throw WTRLabError.invalidURL
        }

        let range = NSRange(path.startIndex..., in: path)

        guard let match = regex.firstMatch(
            in: path,
            range: range
        ),
        let idRange = Range(match.range(at: 1), in: path),
        let id = Int(path[idRange]) else {
            throw WTRLabError.invalidURL
        }

        return id
    }

    private func nextChapterURL(
        from url: URL,
        currentChapter: Int
    ) -> URL? {
        guard var components = URLComponents(
            url: url,
            resolvingAgainstBaseURL: false
        ) else {
            return nil
        }

        let nextChapter = currentChapter + 1
        let path = components.path

        guard let regex = try? NSRegularExpression(
            pattern: #"chapter[-_]\d+"#,
            options: [.caseInsensitive]
        ) else {
            return nil
        }

        let range = NSRange(path.startIndex..., in: path)

        guard let match = regex.firstMatch(
            in: path,
            range: range
        ),
        let matchedRange = Range(match.range, in: path) else {
            return nil
        }

        let matched = String(path[matchedRange])

        let separator = matched.lowercased().hasPrefix("chapter_")
            ? "chapter_"
            : "chapter-"

        components.path = path.replacingCharacters(
            in: matchedRange,
            with: "\(separator)\(nextChapter)"
        )

        return components.url
    }

    private func replaceTerms(
        in text: String,
        terms: [[String]]
    ) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: #"※(\d+)(?:⛬|〓)"#
        ) else {
            return text
        }

        let range = NSRange(text.startIndex..., in: text)

        let matches = regex.matches(
            in: text,
            range: range
        )

        var result = text

        for match in matches.reversed() {
            guard let indexRange = Range(match.range(at: 1), in: text),
                  let index = Int(text[indexRange]),
                  index < terms.count,
                  !terms[index].isEmpty,
                  let replacementRange = Range(match.range, in: result) else {
                continue
            }

            result.replaceSubrange(
                replacementRange,
                with: terms[index][0]
            )
        }

        return result
    }
}
