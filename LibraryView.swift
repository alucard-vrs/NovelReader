
import SwiftUI
import SwiftData

struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \SavedNovel.updatedAt, order: .reverse)
    private var novels: [SavedNovel]

    var body: some View {
        NavigationStack {
            Group {
                if novels.isEmpty {
                    ContentUnavailableView(
                        "Your library is empty",
                        systemImage: "books.vertical",
                        description: Text("Load a chapter to add its novel to your library.")
                    )
                } else {
                    List {
                        ForEach(novels) { novel in
                            NavigationLink {
                                NovelDetailView(novel: novel)
                            } label: {
                                novelRow(novel)
                            }
                            .listRowInsets(
                                EdgeInsets(
                                    top: 8,
                                    leading: 16,
                                    bottom: 8,
                                    trailing: 16
                                )
                            )
                        }
                        .onDelete(perform: deleteNovels)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Text("\(novels.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func novelRow(_ novel: SavedNovel) -> some View {
        HStack(spacing: 13) {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.indigo.opacity(0.10))
                .frame(width: 46, height: 54)
                .overlay {
                    Image(systemName: "book.closed.fill")
                        .font(.title3)
                        .foregroundStyle(.indigo)
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(novel.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Text(novel.sourceDomain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 10) {
                    Label(
                        "\(novel.chapters.count) chapters",
                        systemImage: "text.book.closed"
                    )

                    Label(
                        formattedListeningTime(novel.totalListeningTime ?? 0),
                        systemImage: "headphones"
                    )

                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }

    private func formattedListeningTime(_ time: TimeInterval) -> String {
        let totalMinutes = Int(time) / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }

        return "\(minutes)m"
    }

    private func deleteNovels(at offsets: IndexSet) {
        let store = LibraryStore(context: modelContext)

        for index in offsets {
            do {
                try store.deleteNovel(novels[index])
            } catch {
                continue
            }
        }
    }
}
