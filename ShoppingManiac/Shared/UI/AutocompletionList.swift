import SwiftUI

/// Inline matches for a focused field. The form provides vertical scrolling.
struct AutocompletionList<Item: CatalogItem>: View {
    let query: String
    let selectedID: String?
    let search: (String) async throws -> [Item]
    var detail: (Item) -> String = { _ in "" }
    let select: (Item) -> Void

    @State private var matches: [Item] = []
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            if let error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
            }
            ForEach(matches) { item in
                Button {
                    select(item)
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(item.name)
                            let subtitle = detail(item)
                            if !subtitle.isEmpty {
                                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                            }
                            duplicateLabel(for: item, detail: subtitle)
                        }
                        Spacer()
                        if item.id == selectedID {
                            Image(systemName: "checkmark").accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item.id == selectedID ? .isSelected : [])
                .accessibilityIdentifier("catalog.suggestion.\(item.id)")
            }
        }
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
        .padding(.top, matches.isEmpty && error == nil ? 0 : 8)
        .task(id: query) { await loadMatches() }
    }

    /// An ID-based ordinal distinguishes records with no other visible difference.
    @ViewBuilder
    private func duplicateLabel(for item: Item, detail subtitle: String) -> some View {
        let duplicates = matches.filter { $0.name == item.name && detail($0) == subtitle }
        if duplicates.count > 1 {
            let position = duplicates.count { $0.id < item.id } + 1
            Text("\(position) of \(duplicates.count)").font(.caption).foregroundStyle(.secondary)
        }
    }

    /// Drop stale rows immediately and discard any result arriving after focus or text changes.
    private func loadMatches() async {
        matches = []
        error = nil
        let text = query.shoppingNormalizedName
        guard !text.isEmpty else { return }
        do {
            try await Task.sleep(for: .milliseconds(250))
            let results = try await search(text)
            try Task.checkCancellation()
            matches = results
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }
}
