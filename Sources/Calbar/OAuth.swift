import AppKit
import CryptoKit
import Network
import Security

/// Signing in to Google or Microsoft without a server: OAuth 2.0 with PKCE, in the user's own
/// browser, answered on a one-off loopback address. Tokens live in the Keychain.
struct OAuthProvider {
    let kind: SourceKind
    let authURL: URL
    let tokenURL: URL
    let clientID: String
    let clientSecret: String?
    let scopes: [String]
    let redirectHost: String
    let extraParams: [String: String]

    static func client(_ key: String) -> String {
        (Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "").trimmingCharacters(in: .whitespaces)
    }

    static var google: OAuthProvider {
        let secret = client("CalbarGoogleClientSecret")
        return OAuthProvider(
            kind: .google,
            authURL: URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!,
            tokenURL: URL(string: "https://oauth2.googleapis.com/token")!,
            clientID: client("CalbarGoogleClientID"),
            clientSecret: secret.isEmpty ? nil : secret,
            scopes: ["openid", "email", "https://www.googleapis.com/auth/calendar.readonly"],
            redirectHost: "127.0.0.1",
            extraParams: ["access_type": "offline", "prompt": "consent select_account"])
    }

    static var microsoft: OAuthProvider {
        OAuthProvider(
            kind: .microsoft,
            authURL: URL(string: "https://login.microsoftonline.com/common/oauth2/v2.0/authorize")!,
            tokenURL: URL(string: "https://login.microsoftonline.com/common/oauth2/v2.0/token")!,
            clientID: client("CalbarMicrosoftClientID"),
            clientSecret: nil,
            scopes: ["openid", "email", "offline_access", "User.Read", "Calendars.Read"],
            redirectHost: "localhost",
            extraParams: ["prompt": "select_account"])
    }

    static func forKind(_ kind: SourceKind) -> OAuthProvider? {
        switch kind {
        case .google: return google
        case .microsoft: return microsoft
        case .mac: return nil
        }
    }

    var isConfigured: Bool { !clientID.isEmpty }
}

struct TokenSet: Codable {
    var accessToken: String
    var refreshToken: String?
    var expiry: Date
}

enum OAuthError: LocalizedError {
    case notConfigured(SourceKind)
    case cancelled
    case timedOut
    case denied(String)
    case badResponse(String)
    case signedOut

    var errorDescription: String? {
        switch self {
        case .notConfigured(let k): return "This copy of Calbar has no \(k.shortTitle) client ID yet. See Config.example.env."
        case .cancelled: return "Sign-in was cancelled."
        case .timedOut: return "Sign-in took too long. Try again."
        case .denied(let why): return "Sign-in didn't finish: \(why)"
        case .badResponse(let why): return why
        case .signedOut: return "Signed out. Sign in again in Settings."
        }
    }
}

enum OAuth {
    /// Opens the provider's sign-in page in the default browser and waits for the answer.
    /// Returns the tokens and the account's email address.
    static func signIn(_ p: OAuthProvider) async throws -> (TokenSet, String) {
        guard p.isConfigured else { throw OAuthError.notConfigured(p.kind) }
        let verifier = randomString(64)
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        let state = randomString(24)

        let server = LoopbackServer(state: state)
        let port = try await server.start()
        defer { server.stop() }
        let redirect = "http://\(p.redirectHost):\(port)"

        var c = URLComponents(url: p.authURL, resolvingAgainstBaseURL: false)!
        var items = [
            URLQueryItem(name: "client_id", value: p.clientID),
            URLQueryItem(name: "redirect_uri", value: redirect),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: p.scopes.joined(separator: " ")),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
        ]
        items += p.extraParams.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        c.queryItems = items
        guard let signInURL = c.url else { throw OAuthError.badResponse("Couldn't make the sign-in address.") }
        await MainActor.run { _ = NSWorkspace.shared.open(signInURL) }

        // Cancelling the task (the Cancel button) stops the server, which ends the wait.
        let answer = try await withTaskCancellationHandler {
            try await server.waitForRedirect(timeout: 300)
        } onCancel: {
            server.stop()
        }
        let q = Dictionary((answer.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        if let error = q["error"] { throw OAuthError.denied(q["error_description"] ?? error) }
        guard q["state"] == state, let code = q["code"] else { throw OAuthError.denied("the answer didn't match this sign-in") }

        var form = ["grant_type": "authorization_code", "code": code, "redirect_uri": redirect,
                    "client_id": p.clientID, "code_verifier": verifier]
        if let secret = p.clientSecret { form["client_secret"] = secret }
        let json = try await post(p.tokenURL, form: form)
        let tokens = try tokenSet(from: json, keeping: nil)
        guard let idToken = json["id_token"] as? String, let email = emailFromIDToken(idToken) else {
            throw OAuthError.badResponse("\(p.kind.shortTitle) didn't say which account this is.")
        }
        return (tokens, email)
    }

    static func refresh(_ p: OAuthProvider, _ tokens: TokenSet) async throws -> TokenSet {
        guard let refresh = tokens.refreshToken else { throw OAuthError.signedOut }
        var form = ["grant_type": "refresh_token", "refresh_token": refresh, "client_id": p.clientID]
        if let secret = p.clientSecret { form["client_secret"] = secret }
        if p.kind == .microsoft { form["scope"] = p.scopes.joined(separator: " ") }
        let json: [String: Any]
        do { json = try await post(p.tokenURL, form: form) } catch OAuthError.denied { throw OAuthError.signedOut }
        return try tokenSet(from: json, keeping: refresh)
    }

    private static func tokenSet(from json: [String: Any], keeping refresh: String?) throws -> TokenSet {
        guard let access = json["access_token"] as? String else { throw OAuthError.badResponse("No access token came back.") }
        let seconds = (json["expires_in"] as? Double) ?? Double(json["expires_in"] as? Int ?? 3600)
        return TokenSet(accessToken: access, refreshToken: (json["refresh_token"] as? String) ?? refresh,
                        expiry: Date().addingTimeInterval(seconds))
    }

    private static func post(_ url: URL, form: [String: String]) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        req.httpBody = form.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
            .joined(separator: "&").data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let why = (json["error_description"] as? String) ?? (json["error"] as? String) ?? "HTTP \(status)"
            throw (400..<500).contains(status) ? OAuthError.denied(why) : OAuthError.badResponse(why)
        }
        return json
    }

    /// The email in an ID token straight from the token endpoint, over HTTPS: read, not verified.
    static func emailFromIDToken(_ token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var b64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64),
              let claims = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        for key in ["email", "preferred_username", "upn"] {
            if let v = claims[key] as? String, v.contains("@") { return v }
        }
        return nil
    }

    private static func randomString(_ count: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes).base64URL
    }
}

extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Answers one browser request on 127.0.0.1 or ::1, then stops. Its state is only touched on `queue`.
final class LoopbackServer: @unchecked Sendable {
    private var listener: NWListener?
    private var continuation: CheckedContinuation<URLComponents, Error>?
    /// An answer that came before anyone waited for it.
    private var pending: URLComponents?
    /// Only an answer carrying this sign-in's state ends the wait; anything else is ignored.
    private let state: String

    init(state: String) { self.state = state }
    private var stopped = false
    private let queue = DispatchQueue(label: "app.calbar.loopback")

    func start() async throws -> UInt16 {
        let params = NWParameters.tcp
        params.requiredInterfaceType = .loopback
        params.allowLocalEndpointReuse = true
        let listener = try NWListener(using: params, on: .any)
        self.listener = listener
        return try await withCheckedThrowingContinuation { cont in
            // The handler runs on `queue` only, so this needs no lock.
            final class Once: @unchecked Sendable { var done = false }
            let once = Once()
            listener.stateUpdateHandler = { state in
                guard !once.done else { return }
                switch state {
                case .ready:
                    once.done = true
                    cont.resume(returning: listener.port?.rawValue ?? 0)
                case .failed(let error):
                    once.done = true
                    cont.resume(throwing: error)
                default: break
                }
            }
            listener.newConnectionHandler = { [weak self] conn in self?.handle(conn) }
            listener.start(queue: queue)
        }
    }

    func waitForRedirect(timeout: TimeInterval) async throws -> URLComponents {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                if self.stopped { cont.resume(throwing: OAuthError.cancelled); return }
                if let early = self.pending {
                    self.pending = nil
                    cont.resume(returning: early)
                    return
                }
                self.continuation = cont
                self.queue.asyncAfter(deadline: .now() + timeout) { self.finish(.failure(OAuthError.timedOut)) }
            }
        }
    }

    func stop() {
        queue.async {
            self.stopped = true
            self.listener?.cancel()
            self.listener = nil
            self.finish(.failure(OAuthError.cancelled))
        }
    }

    private func finish(_ result: Result<URLComponents, Error>) {
        guard let c = continuation else {
            if case .success(let early) = result { pending = early }
            return
        }
        continuation = nil
        c.resume(with: result)
    }

    private func handle(_ conn: NWConnection) {
        conn.start(queue: queue)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            guard let self else { return }
            let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let target = request.split(separator: "\r\n").first?.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
            let components = URLComponents(string: "http://localhost" + target)
            let items = components?.queryItems ?? []
            let isAnswer = items.contains { $0.name == "state" && $0.value == self.state }
                && items.contains { $0.name == "code" || $0.name == "error" }
            let body = isAnswer
                ? "<!doctype html><meta charset=utf-8><title>Calbar</title><body style=\"font: 15px -apple-system, sans-serif; padding: 48px; color: #1d1d1f\"><h2 style=\"font-weight: 600\">You're signed in to Calbar.</h2><p>You can close this tab and go back to Calbar.</p>"
                : "<!doctype html><title>Calbar</title>"
            let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
            conn.send(content: response.data(using: .utf8), completion: .contentProcessed { _ in conn.cancel() })
            if isAnswer, let components { self.finish(.success(components)) }
        }
    }
}

/// Tokens, one Keychain item per account.
enum TokenStore {
    private static let service = "app.calbar.Calbar.oauth"

    static func save(_ tokens: TokenSet, for account: RemoteAccount) {
        guard let data = try? JSONEncoder().encode(tokens) else { return }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account.id]
        let update: [String: Any] = [kSecValueData as String: data]
        if SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    static func load(for account: RemoteAccount) -> TokenSet? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account.id,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(TokenSet.self, from: data)
    }

    static func delete(for account: RemoteAccount) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account.id]
        SecItemDelete(query as CFDictionary)
    }

    /// A fresh access token, refreshed and saved when it's about to run out.
    static func accessToken(for account: RemoteAccount) async throws -> String {
        guard let p = OAuthProvider.forKind(account.kind), var tokens = load(for: account) else { throw OAuthError.signedOut }
        if tokens.expiry < Date().addingTimeInterval(60) {
            tokens = try await OAuth.refresh(p, tokens)
            save(tokens, for: account)
        }
        return tokens.accessToken
    }
}
