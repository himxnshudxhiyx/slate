import Foundation

/// Thin async client over the OpenProject API v3.
///
/// Auth is HTTP Basic with the literal username `apikey` and the token as the
/// password, which is what OpenProject expects for personal API tokens.
struct OPClient {
    var baseURL: URL
    var apiKey: String
    var session: URLSession = .shared

    // MARK: - Reads

    func me() async throws -> OPUser {
        try await get("users/me")
    }

    func projects() async throws -> [OPProject] {
        let page: OPCollection<OPProject> = try await get("projects", query: ["pageSize": "200"])
        return page.elements.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func statuses() async throws -> [OPStatus] {
        let page: OPCollection<OPStatus> = try await get("statuses", query: ["pageSize": "200"])
        return page.elements
    }


    func workPackage(id: Int) async throws -> OPWorkPackage {
        try await get("work_packages/\(id)")
    }

    /// Direct children of *any* of `parentIDs`, in one request.
    ///
    /// The `parent` filter takes multiple values, so a whole level of the tree
    /// costs one round trip — walking children node-by-node would be hundreds.
    func children(ofAny parentIDs: [Int]) async throws -> [OPWorkPackage] {
        try await batched(parentIDs) { chunk in
            try await self.allPages(path: "work_packages", filters: [
                ["parent": ["operator": "=", "values": chunk.map(String.init)]]
            ])
        }
    }

    func workPackages(ids: [Int]) async throws -> [OPWorkPackage] {
        try await batched(ids) { chunk in
            try await self.allPages(path: "work_packages", filters: [
                ["id": ["operator": "=", "values": chunk.map(String.init)]]
            ])
        }
    }

    /// Relations where any of `ids` is either end.
    func relations(involving ids: [Int]) async throws -> [OPRelation] {
        try await batched(ids) { chunk in
            try await self.allPages(path: "relations", filters: [
                ["involved": ["operator": "=", "values": chunk.map(String.init)]]
            ])
        }
    }

    /// Filter values go in the query string, and a few hundred ids makes a URL
    /// long enough for a server or proxy to reject outright — which silently
    /// emptied the related-items list. Split into chunks that always fit.
    private func batched<T>(_ ids: [Int], _ work: ([Int]) async throws -> [T]) async throws -> [T] {
        guard !ids.isEmpty else { return [] }
        var all: [T] = []
        for chunk in stride(from: 0, to: ids.count, by: 100).map({ Array(ids[$0..<min($0 + 100, ids.count)]) }) {
            all.append(contentsOf: try await work(chunk))
        }
        return all
    }

    /// Every work package in a project, following pagination.
    ///
    /// Slate builds the hierarchy locally from each package's `parent` link
    /// rather than walking children endpoint-by-endpoint — one project is a
    /// couple of round trips, and it lets any node become the board's root.
    func workPackages(projectID: Int, onProgress: (@Sendable (Int, Int) -> Void)? = nil) async throws -> [OPWorkPackage] {
        var all: [OPWorkPackage] = []
        var offset = 1
        let pageSize = 200

        while true {
            let page: OPCollection<OPWorkPackage> = try await get(
                "projects/\(projectID)/work_packages",
                query: ["pageSize": "\(pageSize)", "offset": "\(offset)"]
            )
            all.append(contentsOf: page.elements)
            onProgress?(all.count, page.total ?? all.count)

            let total = page.total ?? all.count
            if all.count >= total || page.elements.isEmpty { break }
            offset += 1
            if offset > 50 { break } // 10k packages is far past anything sane
        }
        return all
    }

    /// Statuses this particular work package is actually allowed to move to.
    /// OpenProject drives these from the type's workflow, so the global status
    /// list would offer transitions the server then rejects.
    func allowedStatuses(workPackageID: Int) async throws -> [OPStatus] {
        var request = try makeRequest("work_packages/\(workPackageID)/form", method: "POST")
        request.httpBody = Data("{}".utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let data = try await send(request)
        struct Form: Decodable {
            var embedded: Embedded
            struct Embedded: Decodable {
                var schema: Schema
                struct Schema: Decodable {
                    var status: StatusSchema
                    struct StatusSchema: Decodable {
                        var links: Links
                        struct Links: Decodable { var allowedValues: [OPLink]? }
                        enum CodingKeys: String, CodingKey { case links = "_links" }
                    }
                }
            }
            enum CodingKeys: String, CodingKey { case embedded = "_embedded" }
        }
        let form = try JSONDecoder().decode(Form.self, from: data)
        return (form.embedded.schema.status.links.allowedValues ?? []).compactMap { link in
            guard let id = link.id, let title = link.title else { return nil }
            return OPStatus(id: id, name: title)
        }
    }

    // MARK: - Writes

    /// OpenProject uses optimistic locking, so the caller must pass the
    /// `lockVersion` it last read. A stale one fails loudly instead of silently
    /// stomping someone else's edit.
    @discardableResult
    func updateStatus(workPackageID: Int, statusID: Int, lockVersion: Int) async throws -> OPWorkPackage {
        var request = try makeRequest("work_packages/\(workPackageID)", method: "PATCH")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "lockVersion": lockVersion,
            "_links": ["status": ["href": "/api/v3/statuses/\(statusID)"]]
        ])

        let data = try await send(request)
        return try JSONDecoder().decode(OPWorkPackage.self, from: data)
    }


    // MARK: - Plumbing

    /// Runs a filtered collection query to exhaustion.
    private func allPages<T: Decodable>(path: String, filters: [[String: Any]]) async throws -> [T] {
        let json = String(decoding: try JSONSerialization.data(withJSONObject: filters), as: UTF8.self)
        var all: [T] = []
        var offset = 1

        while true {
            let page: OPCollection<T> = try await get(path, query: [
                "filters": json, "pageSize": "200", "offset": "\(offset)"
            ])
            all.append(contentsOf: page.elements)
            let total = page.total ?? all.count
            if all.count >= total || page.elements.isEmpty { break }
            offset += 1
            if offset > 25 { break }
        }
        return all
    }

    private func get<T: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> T {
        let request = try makeRequest(path, method: "GET", query: query)
        let data = try await send(request)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw OPError.decoding(path: path, underlying: error)
        }
    }

    private func makeRequest(_ path: String, method: String, query: [String: String] = [:]) throws -> URLRequest {
        guard var components = URLComponents(url: baseURL.appendingPathComponent("api/v3/\(path)"),
                                             resolvingAgainstBaseURL: false) else {
            throw OPError.badURL
        }
        if !query.isEmpty {
            // The filters value is JSON; URLComponents would leave []{}" intact
            // and OpenProject rejects that, so encode strictly by hand.
            let allowed = CharacterSet(charactersIn:
                "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
            components.percentEncodedQuery = query
                .sorted { $0.key < $1.key }
                .map { key, value in
                    let encoded = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                    return "\(key)=\(encoded)"
                }
                .joined(separator: "&")
        }
        guard let url = components.url else { throw OPError.badURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.authHeader(apiKey: apiKey), forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30
        return request
    }

    static func authHeader(apiKey: String) -> String {
        "Basic " + Data("apikey:\(apiKey)".utf8).base64EncodedString()
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw OPError.network(error)
        }

        guard let http = response as? HTTPURLResponse else { return data }
        guard (200..<300).contains(http.statusCode) else {
            let payload = try? JSONDecoder().decode(OPErrorPayload.self, from: data)
            throw OPError.server(status: http.statusCode, message: payload?.message)
        }
        return data
    }
}

enum OPError: LocalizedError {
    case badURL
    case network(URLError)
    case server(status: Int, message: String?)
    case decoding(path: String, underlying: Error)

    var errorDescription: String? {
        switch self {
        case .badURL:
            return "That doesn't look like a valid OpenProject address."
        case .network(let error):
            switch error.code {
            case .notConnectedToInternet: return "No internet connection."
            case .cannotFindHost, .cannotConnectToHost:
                return "Couldn't reach that server. Check the address, and whether you need to be on the VPN."
            case .timedOut: return "The server took too long to respond."
            case .secureConnectionFailed, .serverCertificateUntrusted:
                return "The server's HTTPS certificate wasn't trusted."
            default: return error.localizedDescription
            }
        case .server(let status, let message):
            switch status {
            case 401: return "That API key was rejected. Generate a new one under My account → Access tokens → API."
            case 403: return message ?? "Your account doesn't have permission for that."
            case 404: return message ?? "Not found on this server."
            case 409: return "Someone else changed this in OpenProject. Refresh and try again."
            case 422: return message ?? "OpenProject rejected the change."
            default:  return message ?? "OpenProject returned HTTP \(status)."
            }
        case .decoding(let path, _):
            return "Couldn't read the response from \(path). Is this an OpenProject server?"
        }
    }
}
