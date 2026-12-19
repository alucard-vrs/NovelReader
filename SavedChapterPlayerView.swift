
import SwiftUI
import SwiftData

struct SavedChapterPlayerView: View {
    @Environment(\.modelContext) private var modelContext

    let novel: SavedNovel
    let savedChapter: SavedChapter

    @StateObject private var playback = SpeechPlaybackManager.shared
    @StateObject private var authManager = WTRLabAuthManager()

    @State private var chapterText = ""
    @State private var isLoading = true
    @State private var hasLoaded = false
    @State private var loadingError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(novel.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Text(savedChapter.title)
                        .font(.title2.bold())

                    Text(isLoading ? "Loading chapter…" : "Saved chapter")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 16) {
                    ProgressView(value: playback.progress)
                        .tint(.indigo)

                    Text(playback.progressDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 22) {
                        controlButton("backward.end.fill", action: playback.previous)

                        controlButton(
                            "gobackward.5",
                            action: playback.rewindApproximatelyFiveSeconds
                        )

                        Button(action: playback.playPause) {
                            Image(
                                systemName: playback.playbackState == .playing
                                ? "pause.fill"
                                : "play.fill"
                            )
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 66, height: 66)
                            .background(.indigo, in: Circle())
                        }
                        .disabled(!playback.canPlay)

                        controlButton(
                            "goforward.5",
                            action: playback.forwardApproximatelyFiveSeconds
                        )

                        controlButton("forward.end.fill", action: playback.next)
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("Reading speed", systemImage: "speedometer")

                            Spacer()

                            Text(String(format: "%.2fx", playback.rate / 0.5))
                                .foregroundStyle(.indigo)
                                .monospacedDigit()
                        }

                        Slider(
                            value: Binding(
                                get: { playback.rate },
                                set: { playback.setRate($0) }
                            ),
                            in: 0.35...1.0,
                            step: 0.025
                        )
                        .tint(.indigo)
                    }

                    NavigationLink {
                        VoicePickerView(playbackManager: playback)
                    } label: {
                        Label(
                            "Voice and pronunciation",
                            systemImage: "waveform.badge.mic"
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Button(role: .destructive, action: playback.stop) {
                        Label("Stop playback", systemImage: "stop.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(!playback.canPlay)
                }
                .padding(18)
                .background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 20)
                )

                VStack(alignment: .leading, spacing: 10) {
                    Label("Chapter text", systemImage: "text.alignleft")
                        .font(.headline)

                    if isLoading {
                        ProgressView("Downloading chapter…")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text(chapterText)
                            .font(.body)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                    }
                }
                .padding(18)
                .background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 20)
                )

                if let loadingError {
                    Label(
                        loadingError,
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                }

                if let error = playback.errorMessage {
                    Label(
                        error,
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.footnote)
                    .foregroundStyle(.red)
                }
            }
            .padding(18)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Listening")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard !hasLoaded else {
                return
            }

            hasLoaded = true
            await loadChapter()
        }
    }

    private func controlButton(
        _ symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.primary)
        }
        .disabled(!playback.canPlay)
    }

    @MainActor
    private func loadChapter() async {
        isLoading = true
        loadingError = nil

        playback.onProgressChanged = { chapter, chunkIndex in
            guard chapter.id == savedChapter.id else {
                return
            }

            do {
                try LibraryStore(context: modelContext).saveProgress(
                    novel: novel,
                    chapter: savedChapter,
                    chunkIndex: chunkIndex
                )
            } catch {
                loadingError = "Unable to save reading progress."
            }
        }

        playback.onListeningTimeChanged = { chapter, elapsed in
            guard chapter.id == savedChapter.id,
                  elapsed > 0 else {
                return
            }

            novel.totalListeningTime = (novel.totalListeningTime ?? 0) + elapsed
            novel.updatedAt = .now

            do {
                try modelContext.save()
            } catch {
                loadingError = "Unable to save listening time."
            }
        }

        do {
            await authManager.restoreSession()

            guard let url = URL(string: savedChapter.urlString) else {
                throw WebPageLoaderError.invalidURL
            }

            let loaded = try await ChapterContentLoader.load(
                from: url,
                wtrLabCookie: authManager.cookie
            )

            let article = loaded.article

            savedChapter.title = article.title
            savedChapter.text = ""
            savedChapter.nextURLString = article.nextURL?.absoluteString

            novel.lastOpenedAt = .now
            novel.updatedAt = .now

            chapterText = article.text

            let chapter = Chapter(
                id: savedChapter.id,
                url: loaded.url,
                title: article.title,
                text: article.text
            )

            playback.load(
                chapter: chapter,
                startingAt: savedChapter.lastReadChunkIndex ?? 0
            )

            try modelContext.save()
            playback.start()
        } catch let error as LocalizedError {
            loadingError = error.errorDescription
                ?? "Unable to load this chapter."
        } catch {
            loadingError = error.localizedDescription
        }

        isLoading = false
    }
}
