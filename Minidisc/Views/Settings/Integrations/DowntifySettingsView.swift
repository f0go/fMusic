import SwiftUI

struct DowntifySettingsView: View {
    @Environment(\.appContainer) private var container
    private enum Field: Hashable { case url, username, password }
    @FocusState private var focusedField: Field?
    @State private var url = ""
    @State private var username = ""
    @State private var password = ""
    @State private var proxySignInRequired = false
    @State private var showingProxySignIn = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                TextField("Server URL", text: $url)
                    .focused($focusedField, equals: .url)
                    .textContentType(.URL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Username", text: $username)
                    .focused($focusedField, equals: .username)
                    .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Password", text: $password).textContentType(.password)
                    .focused($focusedField, equals: .password)
                Button("Connect") { Task { await connect() } }
                    .disabled(busy || url.isEmpty || username.isEmpty || password.isEmpty)
                if busy { ProgressView() }
                if let error { Text(error).foregroundStyle(.red) }
                if proxySignInRequired {
                    Button("Sign in to Umbrel") { showingProxySignIn = true }
                }
            } header: { Text("Downtify") } footer: {
                Text("Connect to your Downtify server to search and send music to its download queue.")
            }
            if container?.downtifySettings.baseURL.isEmpty == false {
                Section {
                    Label("Connected", systemImage: "checkmark.circle")
                    Button("Disconnect", role: .destructive) {
                        Task {
                            do { try await container?.downtifySettings.disconnect() }
                            catch { self.error = UserFacingError.from(error).displayMessage }
                        }
                    }.disabled(busy)
                }
            }
        }
        .navigationTitle("Downtify")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingProxySignIn) {
            if let address = URL(string: url) {
                DowntifyProxySignInView(url: address) { cookies in
                    do {
                        try await container?.downtifySettings.saveProxyCookies(cookies, for: url)
                        proxySignInRequired = false
                        error = nil
                    } catch {
                        self.error = UserFacingError.from(error).displayMessage
                    }
                }
            }
        }
        .onAppear { url = container?.downtifySettings.baseURL ?? "" }
    }

    private func connect() async {
        guard let settings = container?.downtifySettings else { return }
        focusedField = nil
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await settings.connect(url: url, username: username, password: password)
            password = ""
        } catch {
            if case DowntifyError.proxySignIn = error { proxySignInRequired = true }
            self.error = (error as? DowntifyError)?.message ?? UserFacingError.from(error).displayMessage
        }
    }
}
