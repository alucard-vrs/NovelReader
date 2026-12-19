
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
                        "Your Library Is Empty",
                        systemImage: "books.vertical",
                        description: Text("Novels you save while reading will appear here.")
                    )
                } else {
                    List {
                        ForEach(novels) { novel in
                            NavigationLink {
                                NovelDetailView(novel: novel)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(novel.title)
                                        .font(.headline)

                                    Text(novel.sourceDomain)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)

                                    Text("\(novel.chapters.count) chapters")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .onDelete(perform: deleteNovels)
                    }
                }
            }
            .navigationTitle("Library")
            .toolbar {
                if !novels.isEmpty {
                    EditButton()
                }
            }
        }
    }

    private func deleteNovels(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(novels[index])
        }

        try? modelContext.save()
    }
}
