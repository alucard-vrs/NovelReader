
import SwiftUI
import SwiftData

struct NovelDetailView: View {
    @Environment(\.modelContext) private var modelContext

    @Bindable var novel: SavedNovel

    @State private var chapters: [SavedChapter] = []
    @State private var chapterToDelete: SavedChapter?
    @State private var showingDeleteConfirmation = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                novelHeader

                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Chapters")
                            .font(.title2.bold())

                        Spacer()

                        Text("\(chapters.count)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    if chapters.isEmpty {
                        ContentUnavailableView(
                            "No saved chapters",
                            systemImage: "doc.text",
                            description: Text(
                                "Chapters will appear here when you load them."
                            )
                        )
                        .frame(maxWidth: .infinity)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(chapters) { chapter in
                                chapterRow(chapter)

                                if chapter.id != chapters.last?.id {
                                    Divider()
                                        .padding(.leading, 62)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .background(
                            .background,
                            in: RoundedRectangle(cornerRadius: 22)
                        )
                    }
                }
            }
            .padding(18)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Novel")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            refreshChapters()
        }
        .confirmationDialog(
            "Delete this chapter?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete chapter", role: .destructive) {
                deleteSelectedChapter()
            }

            Button("Cancel", role: .cancel) {
                chapterToDelete = nil
            }
        } message: {
            Text("The chapter will be removed from your library.")
        }
    }

    private var novelHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "book.closed.fill")
                .font(.system(size: 28))
                .foregroundStyle(.indigo)
                .frame(width: 56, height: 56)
                .background(
                    Color.indigo.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 16)
                )

            Text(novel.title)
                .font(.title2.bold())
                .fixedSize(horizontal: false, vertical: true)

            Text(novel.sourceDomain)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Divider()

            HStack(spacing: 22) {
                Label(
                    "\(chapters.count) chapters",
                    systemImage: "text.book.closed"
                )

                Label("In library", systemImage: "bookmark")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(
            .background,
            in: RoundedRectangle(cornerRadius: 22)
        )
    }

    private func chapterRow(_ chapter: SavedChapter) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink {
                SavedChapterDetailView(chapter: chapter)
            } label: {
                HStack(alignment: .top, spacing: 14) {
                    chapterNumberView(chapter)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(chapter.title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("Open chapter details")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 5)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 12) {
                Spacer()

                NavigationLink {
                    SavedChapterPlayerView(
                        novel: novel,
                        savedChapter: chapter
                    )
                } label: {
                    Label("Listen", systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(
                            .indigo,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)

                Menu {
                    NavigationLink {
                        SavedChapterPlayerView(
                            novel: novel,
                            savedChapter: chapter
                        )
                    } label: {
                        Label("Listen", systemImage: "play.fill")
                    }

                    ShareLink(item: chapter.urlString) {
                        Label(
                            "Share chapter URL",
                            systemImage: "square.and.arrow.up"
                        )
                    }

                    Button(role: .destructive) {
                        chapterToDelete = chapter
                        showingDeleteConfirmation = true
                    } label: {
                        Label("Delete chapter", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .frame(width: 38, height: 38)
                        .background(
                            Color.secondary.opacity(0.10),
                            in: Circle()
                        )
                }
            }
        }
        .padding(.vertical, 16)
    }

    private func chapterNumberView(_ chapter: SavedChapter) -> some View {
        let number = LibraryStore.extractChapterNumber(
            from: chapter.urlString,
            title: chapter.title
        )

        return RoundedRectangle(cornerRadius: 12)
            .fill(Color.indigo.opacity(0.10))
            .frame(width: 48, height: 48)
            .overlay {
                if let number {
                    Text("\(number)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.indigo)
                        .monospacedDigit()
                } else {
                    Image(systemName: "doc.text")
                        .font(.subheadline)
                        .foregroundStyle(.indigo)
                }
            }
    }

    private func refreshChapters() {
        chapters = LibraryStore(context: modelContext)
            .fetchChapters(for: novel)
    }

    private func deleteSelectedChapter() {
        guard let chapter = chapterToDelete else {
            return
        }

        do {
            try LibraryStore(context: modelContext).deleteChapter(chapter)
            chapterToDelete = nil
            refreshChapters()
        } catch {
            chapterToDelete = nil
        }
    }
}

struct SavedChapterDetailView: View {
    let chapter: SavedChapter

    var body: some View {
        List {
            Section("Chapter") {
                Text(chapter.title)
                    .font(.headline)

                LabeledContent("Chapter number") {
                    if let number = LibraryStore.extractChapterNumber(
                        from: chapter.urlString,
                        title: chapter.title
                    ) {
                        Text("\(number)")
                    } else {
                        Text("Not identified")
                            .foregroundStyle(.secondary)
                    }
                }

                LabeledContent("Saved") {
                    Text(chapter.createdAt, style: .date)
                }
            }

            Section("Source") {
                Text(chapter.urlString)
                    .font(.footnote)
                    .textSelection(.enabled)

                ShareLink(item: chapter.urlString) {
                    Label(
                        "Share chapter URL",
                        systemImage: "square.and.arrow.up"
                    )
                }
            }

            Section {
                Label(
                    "Chapter content is downloaded from the original website when opened or played.",
                    systemImage: "info.circle"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Chapter details")
        .navigationBarTitleDisplayMode(.inline)
    }
}
