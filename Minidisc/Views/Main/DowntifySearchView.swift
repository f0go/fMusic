import SwiftUI

struct DowntifySearchView: View {
    let query: String
    @Environment(\.appContainer) private var container
    @State private var results: [DowntifyResult] = []
    @State private var searching = false
    @State private var error: String?
    @State private var downloading: Set<String> = []
    @State private var queued: Set<String> = []
    @State private var settingsPresented = false

    var body: some View {
        List {
            Section {
                HStack {
                    Label("Downtify", systemImage: "arrow.down.circle")
                    Spacer()
                    Button("Configure") { settingsPresented = true }
                }
            } footer: {
                Text("Search songs by name or paste a song, album, or playlist link. Downloads are saved on your Downtify server.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if container?.downtifySettings.baseURL.isEmpty != false {
                ContentUnavailableView {
                    Label("Connect to Downtify", systemImage: "server.rack")
                } description: {
                    Text("Connect to your Downtify server to search and send music to its download queue.")
                } actions: {
                    Button("Configure") { settingsPresented = true }.buttonStyle(.borderedProminent)
                }
                .listRowSeparator(.hidden)
            } else if searching {
                HStack { ProgressView(); Text("Searching…") }
            } else if let error {
                VStack(alignment: .leading, spacing: 12) {
                    Text(error)
                    Button("Retry") { Task { await search() } }
                }
            } else if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && results.isEmpty {
                ContentUnavailableView.search(text: query)
            }
            ForEach(results) { result in
                HStack(spacing: 12) {
                    AsyncImage(url: result.coverURL) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Image(systemName: result.playlistURL == nil ? "music.note" : "music.note.list")
                            .frame(maxWidth: .infinity, maxHeight: .infinity).background(.quaternary)
                    }.frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(result.title).font(.body).lineLimit(2)
                        if !result.subtitle.isEmpty { Text(result.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                    }
                    Spacer(minLength: 4)
                    if downloading.contains(result.id) { ProgressView() }
                    else {
                        Button {
                            Task { await download(result) }
                        } label: {
                            Image(systemName: queued.contains(result.id) ? "checkmark.circle.fill" : "arrow.down.circle")
                                .font(.title2)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(queued.contains(result.id) ? String(localized: "Queued in Downtify") : String(localized: "Download on Downtify"))
                        .disabled(queued.contains(result.id))
                    }
                }.padding(.vertical, 4)
            }
        }
        .listStyle(.plain)
        .task(id: "\(container?.downtifySettings.baseURL ?? "")|\(query)") {
            do { try await Task.sleep(for: .milliseconds(350)); try Task.checkCancellation() }
            catch { return }
            await search()
        }
        .sheet(isPresented: $settingsPresented) {
            NavigationStack {
                DowntifySettingsView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { settingsPresented = false } } }
            }
        }
    }

    private func search() async {
        results = []
        error = nil
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty, let settings = container?.downtifySettings, !settings.baseURL.isEmpty else { return }
        searching = true
        defer { searching = false }
        do {
            let client = try await settings.client()
            let found = try await client.search(term)
            try Task.checkCancellation()
            results = found
        } catch {
            if !UserFacingError.isCancellation(error) {
                self.error = (error as? DowntifyError)?.message ?? UserFacingError.from(error).displayMessage
            }
        }
    }

    private func download(_ result: DowntifyResult) async {
        guard let settings = container?.downtifySettings else { return }
        downloading.insert(result.id)
        defer { downloading.remove(result.id) }
        do {
            let client = try await settings.client()
            try await client.download(result)
            queued.insert(result.id)
        } catch {
            container?.toastService.showError((error as? DowntifyError)?.message ?? UserFacingError.from(error).displayMessage)
        }
    }
}
