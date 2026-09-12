import Foundation
import Observation

/// Owns the OpenProject link: where it points, who you are, which project, and
/// the token (which lives in the Keychain, not here).
@Observable
@MainActor
final class OPConnection {
    static let shared = OPConnection()

    enum State: Equatable {
        case disconnected
        case connecting
        case connected(userName: String)
        case failed(String)
    }

    private(set) var state: State = .disconnected
    private(set) var projects: [OPProject] = []

    var serverAddress: String {
        didSet { defaults.set(serverAddress, forKey: Keys.server) }
    }
    private(set) var projectID: Int? {
        didSet { defaults.set(projectID ?? 0, forKey: Keys.projectID) }
    }
    private(set) var projectName: String? {
        didSet { defaults.set(projectName, forKey: Keys.projectName) }
    }

    private let defaults = UserDefaults.standard
    private enum Keys {
        static let server = "op.serverAddress"
        static let projectID = "op.projectID"
        static let projectName = "op.projectName"
    }

    private init() {
        serverAddress = defaults.string(forKey: Keys.server) ?? "https://openproject.livekeeping.com"
        let storedProject = defaults.integer(forKey: Keys.projectID)
        projectID = storedProject > 0 ? storedProject : nil
        projectName = defaults.string(forKey: Keys.projectName)
    }

    // MARK: - Derived

    /// Accepts "openproject.livekeeping.com", a trailing slash, or a pasted
    /// "…/api/v3" and normalises all of them to the server root.
    static func normalise(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard var components = URLComponents(string: text), let host = components.host, host.contains(".") else {
            return nil
        }
        components.scheme = components.scheme == "http" ? "http" : "https"
        var path = components.path
        for suffix in ["/api/v3/", "/api/v3", "/api/", "/api"] where path.hasSuffix(suffix) {
            path = String(path.dropLast(suffix.count))
            break
        }
        components.path = path.hasSuffix("/") ? String(path.dropLast()) : path
        components.query = nil
        components.fragment = nil
        return components.url
    }

    var normalisedURL: URL? { Self.normalise(serverAddress) }

    var keychainAccount: String { normalisedURL?.host ?? "openproject" }

    var storedKey: String? { Keychain.read(account: keychainAccount) }

    /// Slate addresses work packages by id, so a key is all that's required —
    /// the project comes from whatever package you load.
    var isConfigured: Bool { storedKey != nil }

    var client: OPClient? {
        guard let url = normalisedURL, let key = storedKey else { return nil }
        return OPClient(baseURL: url, apiKey: key)
    }

    // MARK: - Actions

    /// Verifies the key against `users/me` before storing it, so a bad token
    /// never gets written to the Keychain.
    func connect(apiKey: String) async {
        guard let url = normalisedURL else {
            state = .failed("That doesn't look like a valid OpenProject address.")
            return
        }
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            state = .failed("Enter your API key.")
            return
        }

        state = .connecting
        let client = OPClient(baseURL: url, apiKey: key)
        do {
            let user = try await client.me()
            try Keychain.save(key, account: url.host ?? "openproject")
            state = .connected(userName: user.name)
            await loadProjects()
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Re-validates a key already in the Keychain, on launch.
    func restore() async {
        guard let client else { return }
        state = .connecting
        do {
            let user = try await client.me()
            state = .connected(userName: user.name)
            await loadProjects()
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func loadProjects() async {
        guard let client else { return }
        do { projects = try await client.projects() } catch { projects = [] }
    }


    func select(_ project: OPProject) {
        projectID = project.id
        projectName = project.name
    }

    func disconnect() {
        Keychain.delete(account: keychainAccount)
        projectID = nil
        projectName = nil
        projects = []
        state = .disconnected
    }
}
