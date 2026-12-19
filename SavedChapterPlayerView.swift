
import SwiftUI
import SwiftData

struct SavedChapterPlayerView: View {
    @Environment(\.modelContext) private var modelContext

    let novel: SavedNovel
    let savedChapter: SavedChapter

    @StateObject private var playback = SpeechPlaybackManager()
    @State private var hasLoaded = false

    private var readerChapter: Chapter {
        Chapter(
            id: savedChapter.id,
            url: URL(string: savedChapter.urlString) ?? URL(fileURLWithPath: "/"),
            title: savedChapter.title,
            text: savedChapter.text
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(novel.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Text(savedChapter.title)
                        .font(.title2.bold())

                    Text("Saved chapter")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 18) {
                    ProgressView(value: playback.progress)
                        .tint(.indigo)

                    Text(playback.progressDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 30) {
                        Button(action: playback.previous) {
                            Image(systemName: "backward.end.fill")
                                .font(.title3)
                        }
                        .disabled(!playback.canPlay)

                        Button(action: playback.rewindApproximatelyFiveSeconds) {
                            Image(systemName: "gobackward.5")
                                .font(.title2)
                        }
                        .disabled(!playback.canPlay)

                        Button(action: playback.playPause) {
                            Image(
                                systemName: playback.playbackState == .playing
                                    ? "pause.fill"
                                    : "play.fill"
                            )
                            .font(.system(size: 27, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 68, height: 68)
                            .background(Color.indigo, in: Circle())
                        }
                        .disabled(!playback.canPlay)

                        Button(action: playback.forwardApproximatelyFiveSeconds) {
                            Image(systemName: "goforward.5")
                                .font(.title2)
                        }
                        .disabled(!playback.canPlay)

                        Button(action: playback.next) {
                            Image(systemName: "forward.end.fill")
                                .font(.title3)
                        }
                        .disabled(!playback.canPlay)
                    }
                    .buttonStyle(.plain)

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
                .padding(20)
                .background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 22)
                )

                VStack(alignment: .leading, spacing: 10) {
                    Label("Chapter text", systemImage: "text.alignleft")
                        .font(.headline)

                    Text(savedChapter.text)
                        .font(.body)
                        .lineSpacing(6)
                        .textSelection(.enabled)
                }
                .padding(18)
                .background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 22)
                )

                if let error = playback.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .padding(18)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Listening")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !hasLoaded else {
                return
            }

            hasLoaded = true

            playback.onProgressChanged = { chapter, chunkIndex in
                guard chapter.id == savedChapter.id else {
                    return
                }

                savedChapter.lastReadChunkIndex = chunkIndex
                try? modelContext.save()
            }

            playback.load(
                chapter: readerChapter,
                startingAt: savedChapter.lastReadChunkIndex ?? 0
            )

            playback.start()
        }
        .onDisappear {
            playback.stop()
        }
    }
}
