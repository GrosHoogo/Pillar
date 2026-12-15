import Foundation
import Security
import os
import PillarCore

/// Fetches the real usage limits of the signed-in Claude account.
///
/// Reads the login Claude Code already stored in the Keychain (macOS asks for permission, naming Pillar),
/// then makes one request to api.anthropic.com. This endpoint is not a documented public API and may change.
/// The token stays in memory for the duration of the request: it is never written, logged or refreshed here.
enum ClaudeLimitsClient {
    enum Failure: Error, Equatable {
        case notSignedIn            // no Claude Code login in the Keychain
        case keychainDenied         // the user refused (or cancelled) the Keychain prompt
        case loginExpired           // Claude Code's saved login expired: Claude Code must refresh it
        case tokenRejected          // the token the user pasted was refused (wrong, revoked, or lacks the scope)
        case rateLimited
        case unavailable(String)    // network or unexpected response
    }

    private static let log = Logger(subsystem: "app.pillar.Pillar", category: "claude-limits")
    private static let keychainService = "Claude Code-credentials"
    private static let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!

    /// Blocking (Keychain prompts can wait on the user): call from a background task.
    nonisolated static func fetch() async -> Result<ClaudeLimits, Failure> {
        let credentials: ClaudeLimitsParser.Credentials
        let usingPastedToken: Bool
        if let pasted = ClaudeTokenStore.read() {
            // A token the user gave Pillar takes priority; the Keychain of Claude Code is not touched.
            credentials = .init(accessToken: pasted, expiresAt: nil, plan: nil)
            usingPastedToken = true
        } else {
            usingPastedToken = false
            switch readCredentials() {
            case .success(let c): credentials = c
            case .failure(let f): return .failure(f)
            }
            if let expiry = credentials.expiresAt, expiry <= Date() { return .failure(.loginExpired) }
        }

        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.setValue("Bearer \(credentials.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Pillar", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            log.info("usage request finished with HTTP \(status)")
            switch status {
            case 200:
                guard let limits = ClaudeLimitsParser.limits(from: data, plan: credentials.plan) else {
                    return .failure(.unavailable("Unexpected response from Anthropic."))
                }
                return .success(limits)
            case 401, 403: return .failure(usingPastedToken ? .tokenRejected : .loginExpired)
            case 429: return .failure(.rateLimited)
            default: return .failure(.unavailable("Anthropic answered with HTTP \(status)."))
            }
        } catch {
            return .failure(.unavailable("Could not reach Anthropic (\((error as? URLError)?.code.rawValue ?? 0))."))
        }
    }

    nonisolated private static func readCredentials() -> Result<ClaudeLimitsParser.Credentials, Failure> {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data, let c = ClaudeLimitsParser.credentials(from: data) else { return .failure(.notSignedIn) }
            return .success(c)
        case errSecItemNotFound:
            return .failure(.notSignedIn)
        case errSecUserCanceled, errSecAuthFailed, errSecInteractionNotAllowed:
            log.info("keychain access declined (\(status))")
            return .failure(.keychainDenied)
        default:
            log.error("keychain read failed (\(status))")
            return .failure(.unavailable("Keychain error \(status)."))
        }
    }
}
