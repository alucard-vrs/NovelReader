
import SwiftUI
import SwiftData

struct ReaderView: View {
    @Environment(\.modelContext) private var modelContext

    @StateObject private var playback = SpeechPlaybackManager.shared
    @StateObject private var wtrLabSession = WTRLabSession()
    @StateObject private var wtrLabAuthManager = WTRLabAuthManager()

    @AppStorage("novelReaderDarkMode") private var isDarkMode = false

    @State private var urlString = ""
    @State private var currentChapter: Chapter?
    @State private var nextChapterURL: URL?
    @State private var savedNovel: SavedNovel?
    @State private var savedChapter: SavedChapter?
    @State private var isLoading = false
    @State private var loadingError: String?

    @FocusState private var urlFieldFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    sourceCard
                    playerCard
                }
                .padding(18)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                playback.onProgressChanged = { chapter, chunkIndex in
                    guard let novel = savedNovel,
                          let saved = novel.chapters.first(where: {
                              $0.id == chapter.id
                          }) else {
                        return
                    }

                    do {
                        try LibraryStore(context: modelContext).saveProgress(
                            novel: novel,
                            chapter: saved,
                            chunkIndex: chunkIndex
                        )
                    } catch {
                        loadingError = "Unable to save reading progress."
                    }
                }
            }
            .onChange(of: playback.completedChapterID) { _, completedID in
                guard let currentChapter,
                      completedID == currentChapter.id,
                      let nextChapterURL else {
                    return
                }

                loadChapter(
                    from: nextChapterURL,
                    automaticallyStart: true
                )
            }
            .onChange(of: wtrLabAuthManager.cookie) { _, cookie in
                wtrLabSession.cookie = cookie
            }
            .task {
                await wtrLabAuthManager.restoreSession()
                wtrLabSession.cookie = wtrLabAuthManager.cookie
                await restoreLastSession()
            }
        }
        .tint(.indigo)
        .preferredColorScheme(isDarkMode ? .dark : .light)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image("NovelReaderLogo")
                .resizable()
                .scaledToFill()
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 14))

            VStack(alignment: .leading, spacing: 3) {
                Text("NovelReader")
                    .font(.title2.bold())

                Text("Your stories, read aloud")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                isDarkMode.toggle()
            } label: {
                Image(systemName: isDarkMode ? "sun.max.fill" : "moon.fill")
                    .font(.title3)
                    .frame(width: 42, height: 42)
                    .background(.regularMaterial, in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Add a chapter", systemImage: "link")
                .font(.headline)

            TextField("Paste chapter URL", text: $urlString)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.go)
                .focused($urlFieldFocused)
                .onSubmit {
                    loadChapter()
                }
                .padding(13)
                .background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12)
                )

            Button(action: loadChapter) {
                HStack {
                    if isLoading {
                        ProgressView().tint(.white)
                        Text("Loading chapter…")
                    } else {
                        Image(systemName: "arrow.down.to.line")
                        Text("Load chapter")
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .foregroundStyle(.white)
                .background(.indigo, in: RoundedRectangle(cornerRadius: 13))
            }
            .disabled(
                isLoading ||
                urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )

            if let loadingError {
                Label(loadingError, systemImage: "exclamationmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 20))
    }

    private var playerCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("NOW PLAYING", systemImage: "waveform")
                    .font(.caption.bold())
                    .foregroundStyle(.indigo)

                Spacer()

                Text(
                    playback.playbackState == .playing
                    ? "Playing"
                    : playback.canPlay ? "Ready" : "Waiting"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(
                    playback.playbackState == .playing ? .green : .secondary
                )
            }

            Text(
                playback.currentChapter?.title ??
                currentChapter?.title ??
                "Ready when you are"
            )
            .font(.title3.bold())
            .lineLimit(3)

            ProgressView(value: playback.progress)
                .tint(.indigo)

            Text(playback.progressDescription)
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                playerButton("backward.end.fill", action: playback.previous)
                Spacer()
                playerButton(
                    "gobackward.5",
                    action: playback.rewindApproximatelyFiveSeconds
                )

                Button(action: playback.playPause) {
                    Image(
                        systemName: playback.playbackState == .playing
                        ? "pause.fill"
                        : "play.fill"
                    )
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 62, height: 62)
                    .background(.indigo, in: Circle())
                }
                .disabled(!playback.canPlay)

                playerButton(
                    "goforward.5",
                    action: playback.forwardApproximatelyFiveSeconds
                )
                Spacer()
                playerButton("forward.end.fill", action: playback.next)
            }
            .buttonStyle(.plain)
            .disabled(!playback.canPlay)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Reading speed")
                    Spacer()
                    Text(String(format: "%.2fx", playback.rate / 0.5))
                        .foregroundStyle(.indigo)
                        .monospacedDigit()
                }
                .font(.subheadline)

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

            if let error = playback.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(18)
        .background(.background, in: RoundedRectangle(cornerRadius: 22))
    }

    private func playerButton(
        _ symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 38, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!playback.canPlay)
    }

    private func configureListeningTracking(
        for novel: SavedNovel,
        chapter: SavedChapter
    ) {
        playback.onListeningTimeChanged = { trackedChapter, elapsed in
            guard trackedChapter.id == chapter.id,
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
    }
    private func loadChapter() {
        urlFieldFocused = false

        guard let url = URL(
            string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        ) else {
            loadingError = "Enter a valid chapter URL."
            return
        }

        loadChapter(from: url, automaticallyStart: false)
    }

    private func loadChapter(
        from url: URL,
        automaticallyStart: Bool
    ) {
        guard !isLoading else {
            return
        }

        isLoading = true
        loadingError = nil

        Task {
            defer {
                isLoading = false
            }

            do {
                await wtrLabAuthManager.restoreSession()
                wtrLabSession.cookie = wtrLabAuthManager.cookie

                let loaded = try await ChapterContentLoader.load(
                    from: url,
                    wtrLabCookie: wtrLabSession.cookie
                )

                guard !Task.isCancelled else {
                    return
                }

                let article = loaded.article
                let pageURL = loaded.url
                let store = LibraryStore(context: modelContext)

                let identifier = article.novelIdentifier?
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                let novelIdentifier = identifier?.isEmpty == false
                    ? identifier
                    : nil

                let extractedTitle = article.novelTitle?
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                let novelTitle = extractedTitle?.isEmpty == false
                    ? extractedTitle!
                    : article.title

                let novel: SavedNovel

                if let novelIdentifier {
                    novel = try store.addNovel(
                        title: novelTitle,
                        url: pageURL,
                        novelIdentifier: novelIdentifier
                    )
                } else if automaticallyStart, let existingNovel = savedNovel {
                    novel = existingNovel
                } else {
                    novel = try store.addNovel(
                        title: novelTitle,
                        url: pageURL
                    )
                }
                
                let chapter = try store.addChapter(
                    to: novel,
                    url: pageURL,
                    title: article.title,
                    nextURL: article.nextURL
                )

                playback.stop()

                let runtimeChapter = Chapter(
                    id: chapter.id,
                    url: pageURL,
                    title: article.title,
                    text: article.text
                )

                savedNovel = novel
                savedChapter = chapter
                currentChapter = runtimeChapter
                nextChapterURL = article.nextURL

                configureListeningTracking(
                    for: novel,
                    chapter: chapter
                )

                playback.load(chapter: runtimeChapter)

                if automaticallyStart {
                    playback.start()
                }
            } catch is CancellationError {
                return
            } catch let error as LocalizedError {
                loadingError = error.errorDescription
                    ?? "The chapter could not be loaded."
            } catch {
                loadingError = error.localizedDescription
            }
        }
    }

    private func restoreLastSession() async {
        do {
            let store = LibraryStore(context: modelContext)

            guard let novel = try store.fetchNovels().first(where: {
                $0.lastReadChapterURL != nil
            }),
            let chapter = store.restoreLastChapter(for: novel),
            let chapterURL = URL(string: chapter.urlString) else {
                return
            }

            savedNovel = novel
            savedChapter = chapter

            configureListeningTracking(
                for: novel,
                chapter: chapter
            )

            let loaded = try await ChapterContentLoader.load(
                from: chapterURL,
                wtrLabCookie: wtrLabSession.cookie
            )

            let article = loaded.article

            chapter.title = article.title
            chapter.text = ""
            chapter.nextURLString = article.nextURL?.absoluteString

            let runtimeChapter = Chapter(
                id: chapter.id,
                url: loaded.url,
                title: article.title,
                text: article.text
            )

            currentChapter = runtimeChapter
            nextChapterURL = article.nextURL

            playback.load(
                chapter: runtimeChapter,
                startingAt: chapter.lastReadChunkIndex ?? novel.lastReadChunkIndex
            )

            try modelContext.save()
        } catch let error as LocalizedError {
            loadingError = error.errorDescription
                ?? "Unable to restore your last reading session."
        } catch {
            loadingError = "Unable to restore your last reading session: \(error.localizedDescription)"
        }
    }
}
