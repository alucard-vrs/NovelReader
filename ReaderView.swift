
import SwiftUI
import SwiftData

struct ReaderView: View {
    @Environment(\.modelContext) private var modelContext

    @StateObject private var playback = SpeechPlaybackManager()
    @StateObject private var wtrLabSession = WTRLabSession()
    @StateObject private var wtrLabAuthManager = WTRLabAuthManager()

    @AppStorage("novelReaderDarkMode") private var isDarkMode = false

    @State private var text = "Paste a few paragraphs here, then tap Play to start listening."
    @State private var urlString = ""
    @State private var currentChapter: Chapter?
    @State private var nextChapterURL: URL?
    @State private var savedNovel: SavedNovel?
    @State private var savedChapter: SavedChapter?
    @State private var isLoading = false
    @State private var loadingError: String?
    @State private var showWTRLabLogin = false

    @FocusState private var urlFieldFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    wtrLabAuthCard
                    sourceCard
                    playerCard
                    chapterCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                playback.onProgressChanged = { chapter, chunkIndex in
                    guard let savedNovel,
                          let savedChapter = savedNovel.chapters.first(where: {
                              $0.urlString == chapter.url.absoluteString
                          }) else {
                        return
                    }

                    do {
                        try LibraryStore(context: modelContext).saveProgress(
                            novel: savedNovel,
                            chapter: savedChapter,
                            chunkIndex: chunkIndex
                        )
                    } catch {
                        loadingError = "Unable to save reading progress."
                    }
                }
            }
            .onChange(of: playback.completedChapterID) { _, completedChapterID in
                guard let currentChapter,
                      completedChapterID == currentChapter.id,
                      let nextChapterURL else {
                    return
                }

                loadChapter(
                    from: nextChapterURL.absoluteString,
                    automaticallyStart: true
                )
            }
            .onChange(of: wtrLabAuthManager.cookie) { _, newCookie in
                wtrLabSession.cookie = newCookie
            }
            .task {
                await wtrLabAuthManager.restoreSession()
                wtrLabSession.cookie = wtrLabAuthManager.cookie
                restoreLastSession()
            }
            .sheet(isPresented: $showWTRLabLogin, onDismiss: {
                wtrLabSession.cookie = wtrLabAuthManager.cookie
            }) {
                WTRLabLoginView(authManager: wtrLabAuthManager)
            }
        }
        .tint(.indigo)
        .preferredColorScheme(isDarkMode ? .dark : .light)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Image("NovelReaderLogo")
                .resizable()
                .scaledToFill()
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityLabel("NovelReader logo")

            VStack(alignment: .leading, spacing: 3) {
                Text("NovelReader")
                    .font(.title2.bold())
                    .tracking(-0.5)

                Text("Your stories, read aloud")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            Button {
                isDarkMode.toggle()
            } label: {
                Image(systemName: isDarkMode ? "sun.max.fill" : "moon.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(isDarkMode ? Color.yellow : Color.indigo)
                    .frame(width: 42, height: 42)
                    .background(.regularMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDarkMode ? "Switch to light mode" : "Switch to dark mode")
            .accessibilityHint("Changes NovelReader's appearance")
        }
    }

    private var wtrLabAuthCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: wtrLabAuthManager.hasSavedSession ? "checkmark.shield.fill" : "lock.shield")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(wtrLabAuthManager.hasSavedSession ? Color.green : Color.indigo)
                    .frame(width: 44, height: 44)
                    .background(
                        (wtrLabAuthManager.hasSavedSession ? Color.green : Color.indigo).opacity(0.11),
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text("WTR-LAB account")
                        .font(.headline)

                    Text(
                        wtrLabAuthManager.hasSavedSession
                            ? "Session available on this device"
                            : "Sign in once to save your session securely"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                    Text(wtrLabAuthManager.statusMessage)
                        .font(.caption2)
                        .foregroundStyle(wtrLabAuthManager.hasSavedSession ? Color.green : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: 10) {
                Button {
                    showWTRLabLogin = true
                } label: {
                    Label(
                        wtrLabAuthManager.hasSavedSession ? "Refresh sign-in" : "Sign in to WTR-LAB",
                        systemImage: "person.crop.circle.badge.checkmark"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)

                if wtrLabAuthManager.hasSavedSession {
                    Button(role: .destructive) {
                        Task {
                            await wtrLabAuthManager.signOut()
                            wtrLabSession.cookie = ""
                        }
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .frame(width: 44, height: 36)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Sign out of WTR-LAB")
                }
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.045), lineWidth: 1)
        }
    }

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading(
                "Add a chapter",
                subtitle: "Paste a webpage link to begin.",
                icon: "link"
            )

            HStack(spacing: 10) {
                Image(systemName: "link")
                    .foregroundStyle(.secondary)

                TextField("Paste chapter URL", text: $urlString)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .submitLabel(.go)
                    .focused($urlFieldFocused)
                    .onSubmit {
                        loadChapter()
                    }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )

            Button(action: loadChapter) {
                HStack(spacing: 9) {
                    if isLoading {
                        ProgressView()
                            .tint(.white)
                        Text("Loading chapter…")
                    } else {
                        Image(systemName: "arrow.down.to.line")
                        Text("Load chapter")
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(.white)
                .background(
                    LinearGradient(
                        colors: [
                            Color.indigo,
                            Color(red: 0.39, green: 0.31, blue: 0.86)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                )
            }
            .buttonStyle(.plain)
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
        .padding(17)
        .background(.background, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.045), lineWidth: 1)
        }
    }

    private var playerCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Label("NOW PLAYING", systemImage: "waveform")
                    .font(.caption.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(.indigo)

                Spacer()

                Text(
                    playback.playbackState == .playing
                        ? "Playing"
                        : playback.canPlay ? "Ready" : "Waiting"
                )
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(
                        playback.playbackState == .playing
                            ? Color.green.opacity(0.13)
                            : Color.secondary.opacity(0.10)
                    )
                )
                .foregroundStyle(
                    playback.playbackState == .playing
                        ? Color.green
                        : Color.secondary
                )
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(playback.currentChapter?.title ?? currentChapter?.title ?? "Ready when you are")
                    .font(.title3.bold())
                    .tracking(-0.3)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                Text(
                    playback.canPlay
                        ? playback.progressDescription
                        : "Load a chapter or paste text below"
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }

            ProgressView(value: playback.progress)
                .tint(.indigo)
                .scaleEffect(x: 1, y: 1.35, anchor: .center)
                .accessibilityLabel("Chapter progress")

            HStack(spacing: 0) {
                playerButton(
                    "backward.end.fill",
                    label: "Previous chunk",
                    action: playback.previous,
                    size: 18
                )

                Spacer(minLength: 8)

                playerButton(
                    "gobackward.5",
                    label: "Rewind",
                    action: playback.rewindApproximatelyFiveSeconds,
                    size: 20
                )

                Spacer(minLength: 8)

                Button(action: playback.playPause) {
                    Image(systemName: playback.playbackState == .playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 66, height: 66)
                        .background(
                            LinearGradient(
                                colors: [Color.indigo, Color.purple],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: Circle()
                        )
                        .shadow(color: Color.indigo.opacity(0.25), radius: 12, x: 0, y: 6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(playback.playbackState == .playing ? "Pause" : "Play")
                .disabled(!playback.canPlay)

                Spacer(minLength: 8)

                playerButton(
                    "goforward.5",
                    label: "Forward",
                    action: playback.forwardApproximatelyFiveSeconds,
                    size: 20
                )

                Spacer(minLength: 8)

                playerButton(
                    "forward.end.fill",
                    label: "Next chunk",
                    action: playback.next,
                    size: 18
                )
            }
            .disabled(!playback.canPlay)

            Divider()

            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "speedometer")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("Reading speed")
                                .font(.subheadline.weight(.medium))

                            Spacer()

                            Text(String(format: "%.2fx", playback.rate / 0.5))
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.indigo)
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
                        .accessibilityLabel("Playback speed")
                    }
                }

                NavigationLink {
                    VoicePickerView(playbackManager: playback)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "waveform.badge.mic")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.indigo)
                            .frame(width: 24)

                        Text("Voice and pronunciation")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack {
                    Label("Background audio", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button("Stop", systemImage: "stop.fill", action: playback.stop)
                        .font(.subheadline.weight(.medium))
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(!playback.canPlay)
                }
            }

            if let error = playback.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .background(.background, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.045), lineWidth: 1)
        }
    }

    private var chapterCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center) {
                sectionHeading(
                    "Chapter text",
                    subtitle: currentChapter == nil
                        ? "Paste text or edit the loaded content."
                        : "This chapter is saved in your library.",
                    icon: "text.alignleft"
                )

                Spacer(minLength: 4)

                if currentChapter != nil {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.title3)
                }
            }

            TextEditor(text: editableText)
                .font(.body)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 220)
                .padding(10)
                .background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
                }

            HStack(spacing: 6) {
                Image(systemName: "externaldrive.fill")
                Text(savedChapter == nil ? "Manual text is not saved" : "Chapter saved locally")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(17)
        .background(.background, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.045), lineWidth: 1)
        }
    }

    private var editableText: Binding<String> {
        Binding(
            get: { text },
            set: { newValue in
                text = newValue
                currentChapter = nil
                nextChapterURL = nil
                savedChapter = nil
                savedNovel = nil
                playback.loadManualText(newValue)
            }
        )
    }

    private func sectionHeading(
        _ title: String,
        subtitle: String,
        icon: String
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.indigo)
                .frame(width: 36, height: 36)
                .background(
                    Color.indigo.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func playerButton(
        _ symbol: String,
        label: String,
        action: @escaping () -> Void,
        size: CGFloat
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 38, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func loadChapter() {
        urlFieldFocused = false
        loadChapter(from: urlString, automaticallyStart: false)
    }

    private func loadChapter(
        from sourceURL: String,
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
                let trimmedURL = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
                let requestedURL = URL(string: trimmedURL)
                let pageURL: URL
                let article: ExtractedArticle

                if let requestedURL, WTRLabExtractor.supports(requestedURL) {
                    guard !wtrLabSession.cookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw WTRLabError.missingCookie
                    }

                    pageURL = requestedURL
                    article = try await WTRLabExtractor().extract(
                        from: requestedURL,
                        cookie: wtrLabSession.cookie
                    )
                } else {
                    let page = try await WebPageLoader().loadPage(from: sourceURL)
                    pageURL = page.url

                    article = try await Task.detached(priority: .userInitiated) {
                        try ArticleExtractor.extract(
                            from: page.html,
                            pageURL: page.url
                        )
                    }.value
                }

                guard !Task.isCancelled else {
                    return
                }

                playback.stop()

                let store = LibraryStore(context: modelContext)
                let novel: SavedNovel

                let extractedIdentifier = article.novelIdentifier?
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                let novelIdentifier = extractedIdentifier?.isEmpty == false
                    ? extractedIdentifier
                    : nil

                let extractedTitle = article.novelTitle?
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                let novelTitle = extractedTitle?.isEmpty == false
                    ? extractedTitle!
                    : article.title

                if let novelIdentifier {
                    novel = try store.addNovel(
                        title: novelTitle,
                        url: pageURL,
                        novelIdentifier: novelIdentifier
                    )
                } else if automaticallyStart, let existingNovel = savedNovel {
                    novel = existingNovel
                    novel.updatedAt = .now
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
                    text: article.text,
                    nextURL: article.nextURL
                )

                savedNovel = novel
                savedChapter = chapter

                let readerChapter = Chapter(
                    id: UUID(),
                    url: pageURL,
                    title: article.title,
                    text: article.text
                )

                currentChapter = readerChapter
                nextChapterURL = article.nextURL
                text = article.text

                playback.load(chapter: readerChapter)

                if automaticallyStart {
                    playback.start()
                }
            } catch is CancellationError {
                return
            } catch let error as LocalizedError {
                loadingError = error.errorDescription ?? "The chapter could not be loaded."
            } catch {
                loadingError = "The chapter could not be loaded."
            }
        }
    }

    private func restoreLastSession() {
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

            let restoredChapter = Chapter(
                id: UUID(),
                url: chapterURL,
                title: chapter.title,
                text: chapter.text
            )

            currentChapter = restoredChapter
            nextChapterURL = chapter.nextURLString.flatMap {
                URL(string: $0)
            }
            text = chapter.text

            playback.load(
                chapter: restoredChapter,
                startingAt: novel.lastReadChunkIndex
            )
        } catch {
            loadingError = "Unable to restore your last reading session."
        }
    }
}
