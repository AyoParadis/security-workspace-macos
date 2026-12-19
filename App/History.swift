import SwiftUI

struct History: View {
    var noMatches: some View {
        VStack(spacing: 12) {
            Text("No matching reviews").font(.headline)
            Button("Clear search") { search = "" }
        }.frame(maxWidth: .infinity).padding()
    }
    @Environment(Store.self) var store
    @State var search = ""
    var body: some View {
        if store.library.reviews.isEmpty {
            ModuleIntro(page: .reviews)
        } else {
            VStack(spacing: 18) {
                HStack {
                    SearchBox("Find a review", text: $search).frame(maxWidth: 300)
                    Spacer()
                }
                WorkspaceScroll {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        let matches = store.library.reviews.filter {
                            search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
                        }
                        if matches.isEmpty { noMatches }
                        ForEach(matches) { review in
                            ReviewRow(run: review, grouped: true).rowDivider(last: review.id == matches.last?.id)
                        }
                    }.padding(5)
                }.collectionSurface().id(search)
            }.padding(28)
        }
    }
}
struct ReviewRow: View {
    @Environment(Store.self) var store
    var run: Review
    var grouped = false
    var body: some View {
        let count = run.openCount
        let clean = run.status == .completed && count == 0
        Button {
            store.open(run.id)
        } label: {
            HStack(spacing: 14) {
                SymbolBadge(
                    symbol: run.status.active
                        ? "waveform.path.ecg"
                        : clean
                            ? "checkmark" : "exclamationmark.triangle",
                    tint: run.status.active
                        ? .blue : clean ? .teal : .orange)
                VStack(alignment: .leading, spacing: 5) {
                    Text(run.name).font(.headline)
                    Text(
                        run.status.active
                            ? run.label
                            : run.started.formatted(date: .abbreviated, time: .shortened) + " · "
                                + (run.full ? "Full" : "Incremental") + " · " + (run.ai ? "Codex" : "Local")
                    ).lineLimit(1).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 5) {
                    Text(run.status.title).fontWeight(.medium)
                    Text("\(count) \(count == 1 ? "finding" : "findings")")
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }.padding(15)
        }.buttonStyle(HoverRow()).background { if !grouped { FrostSurface(radius: 15) } }
    }
}
