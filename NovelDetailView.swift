
import SwiftUI
import SwiftData

struct NovelDetailView: View {
    @Environment(\.modelContext) private var modelContext

    @Bindable var novel: SavedNovel

    private var sortedChapters: [SavedChapter] {
        novel.chapters.sorted {
            $0.orderIndex < $1.orderIndex
        }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(novel.title)
                        .font(.title2)
                        .fontWeight(.bold)

                    Text(novel.sourceDomain)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Text("\(novel.chapters.count) saved chapters")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            }

            Section("Chapters") {
                if sortedChapters.isEmpty {
                    ContentUnavailableView(
                        "No Chapters",
                        systemImage: "doc.text",
                        description: Text("Saved chapters will appear here.")
                    )
                } else {
                    ForEach(sortedChapters) { chapter in
                        HStack {
                            NavigationLink {
                                SavedChapterDetailView(chapter: chapter)
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(chapter.title)
                                        .font(.body)

                                    Text("Chapter \(chapter.orderIndex + 1)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Spacer()

                            NavigationLink {
                                SavedChapterPlayerView(novel: novel, savedChapter: chapter)
                            } label: {
                                Image(systemName: "play.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(.blue)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    .onDelete(perform: deleteChapters)
                }
            }
        }
        .navigationTitle("Novel")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func deleteChapters(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(sortedChapters[index])
        }

        try? modelContext.save()
    }
}

struct SavedChapterDetailView: View {
    let chapter: SavedChapter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(chapter.title)
                    .font(.title2)
                    .fontWeight(.bold)

                Text(chapter.text)
                    .font(.body)
                    .lineSpacing(6)
                    .textSelection(.enabled)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Chapter")
        .navigationBarTitleDisplayMode(.inline)
    }
}
