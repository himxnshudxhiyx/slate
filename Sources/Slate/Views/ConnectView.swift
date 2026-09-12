import SwiftUI
import AppKit

/// First-run page for linking Slate to an OpenProject instance.
struct ConnectView: View {
    @State private var connection = OPConnection.shared
    @State private var apiKey = ""
    @State private var rootField = ""
    @State private var showingHelp = false
    @FocusState private var keyFocused: Bool

    private var isConnected: Bool {
        if case .connected = connection.state { return true }
        return false
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header

                VStack(alignment: .leading, spacing: 22) {
                    serverField
                    keyField

                    if case .failed(let message) = connection.state {
                        banner(message, systemImage: "exclamationmark.triangle.fill", tint: .red)
                    }

                    if isConnected {
                        connectedBanner
                        rootEntry
                    } else {
                        connectButton
                    }
                }
                .padding(Theme.gutter + 8)
                .frame(maxWidth: 560, alignment: .leading)
                .background(Color(nsColor: .controlBackgroundColor),
                            in: RoundedRectangle(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                }

                privacyNote
            }
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            .padding(Theme.gutter + 10)
        }
        .navigationTitle("Project")
        .task {
            if rootField.isEmpty, let id = OPStore.shared.rootID { rootField = "\(id)" }
            // A key already in the Keychain just needs re-validating.
            if connection.storedKey != nil, connection.state == .disconnected {
                await connection.restore()
            }
        }
    }

    // MARK: - Pieces

    private var header: some View {
        VStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 15)
                    .fill(LinearGradient(colors: [Color(red: 0.29, green: 0.47, blue: 0.98),
                                                  Color(red: 0.42, green: 0.29, blue: 0.92)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 58, height: 58)
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.app(25, .medium))
                    .foregroundStyle(.white)
            }
            Text("Connect to OpenProject")
                .font(.app(21, .semibold))
            Text("Pull your work packages into Slate — parent, children, subtasks and bugs.")
                .font(.app(12.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.bottom, 24)
    }

    private var serverField: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Server address")
            TextField("https://openproject.example.com", text: $connection.serverAddress)
                .textFieldStyle(.roundedBorder)
                .font(.app(13))
                .disabled(isConnected)
            if let url = connection.normalisedURL {
                Text("Slate will talk to \(url.absoluteString)/api/v3")
                    .font(.app(10.5))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var keyField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                fieldLabel("API key")
                Spacer()
                Button(showingHelp ? "Hide" : "Where do I find this?") {
                    withAnimation(.snappy) { showingHelp.toggle() }
                }
                .buttonStyle(.plain)
                .font(.app(11))
                .foregroundStyle(.tint)
            }

            SecureField("Paste your API key", text: $apiKey)
                .textFieldStyle(.roundedBorder)
                .font(.app(13))
                .focused($keyFocused)
                .disabled(isConnected)
                .onSubmit(connect)

            if showingHelp {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Text("\(index + 1)")
                                .font(.app(9.5, .bold))
                                .foregroundStyle(.white)
                                .frame(width: 15, height: 15)
                                .background(Color.accentColor, in: Circle())
                            Text(step).font(.app(11.5))
                        }
                    }
                    if let url = connection.normalisedURL {
                        Link("Open access token settings",
                             destination: url.appendingPathComponent("my/access_token"))
                            .font(.app(11.5))
                            .padding(.top, 2)
                    }
                }
                .padding(Theme.rowInset + 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private static let steps = [
        "In OpenProject, click your avatar (top right) and choose My account.",
        "Open Access tokens in the sidebar.",
        "Next to API, click + or Reset to generate a token.",
        "Copy it — OpenProject only shows it once — and paste it above."
    ]

    private var connectButton: some View {
        HStack(spacing: 10) {
            Button(action: connect) {
                if connection.state == .connecting {
                    HStack(spacing: 7) {
                        ProgressView().controlSize(.small)
                        Text("Connecting…")
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Text("Connect").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(apiKey.trimmingCharacters(in: .whitespaces).isEmpty
                      || connection.state == .connecting
                      || connection.normalisedURL == nil)
        }
    }

    private var connectedBanner: some View {
        Group {
            if case .connected(let name) = connection.state {
                banner("Connected as \(name)", systemImage: "checkmark.seal.fill", tint: .green)
            }
        }
    }

    /// No project picker: you address work by id, and the tree can cross projects.
    private var rootEntry: some View {
        VStack(alignment: .leading, spacing: 8) {
            fieldLabel("Work package to load")
            Text("Slate pulls this package, everything beneath it — children, their subtasks, their bugs — and every relation it finds.")
                .font(.app(11.5))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Text("#").font(.app(15, .semibold)).foregroundStyle(.tertiary)
                TextField("10880", text: $rootField)
                    .textFieldStyle(.roundedBorder)
                    .font(.app(14, .medium).monospacedDigit())
                    .frame(width: 120)
                    .onSubmit(loadRoot)
                Button("Load tree", action: loadRoot)
                    .buttonStyle(.borderedProminent)
                    .disabled(Int(rootField.trimmingCharacters(in: .whitespaces)) == nil)
                Spacer()
            }

            Button("Disconnect", role: .destructive) {
                connection.disconnect()
                apiKey = ""
            }
            .font(.app(11.5))
            .padding(.top, 4)
        }
    }

    private func loadRoot() {
        guard let id = Int(rootField.trimmingCharacters(in: .whitespaces)) else { return }
        OPStore.shared.rootID = id
        AppState.shared.section = .project
        Task { await OPStore.shared.load() }
    }

    private var privacyNote: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "lock.fill").font(.app(10))
            Text("Your key is stored in the macOS Keychain and only ever sent to your own server.")
                .font(.app(10.5))
        }
        .foregroundStyle(.tertiary)
        .padding(.top, 16)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.app(9.5, .semibold))
            .foregroundStyle(.secondary)
            .tracking(0.5)
    }

    private func banner(_ message: String, systemImage: String, tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: systemImage).foregroundStyle(tint)
            Text(message).font(.app(12)).textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .padding(Theme.rowInset + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }

    private func connect() {
        let key = apiKey
        Task {
            await connection.connect(apiKey: key)
            if case .connected = connection.state { apiKey = "" }
        }
    }
}
