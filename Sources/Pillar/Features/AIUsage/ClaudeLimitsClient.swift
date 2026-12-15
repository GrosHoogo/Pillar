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
        case rateLimited(retryAfter: TimeInterval)
        case unavailable(String)    // network or unexpected response
    }

    private static let log = Logger(subsystem: "app.pillar.Pillar", category: "claude-limits")
    private static let keychainService = "Claude Code-credentials"
    private static let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!

    /// Blocking (Keychain prompts can wait on the user): call from a background task.
    nonisolated static func fetch() async -> Result<ClaudeLimits, Failure> {
        // 1. A token the user pasted. Long-lived tokens from `claude setup-token` may lack the scope this
        //    endpoint needs, so a refusal falls through to Claude Code's own login instead of failing.
        var pastedRejected = false
        if let pasted = ClaudeTokenStore.read() {
            let result = await request(token: pasted, plan: nil, rejection: .tokenRejected)
            if case .failure(.tokenRejected) = result { pastedRejected = true } else { return result }
        }
        // 2. Claude Code's own login from the Keychain.
        let credentials: ClaudeLimitsParser.Credentials
        switch readCredentials() {
        case .success(let c): credentials = c
        case .failure(let f): return .failure(pastedRejected && f == .notSignedIn ? .tokenRejected : f)
        }
        if let expiry = credentials.expiresAt, expiry <= Date() { return .failure(.loginExpired) }
        return await request(token: credentials.accessToken, plan: credentials.plan, rejection: .loginExpired)
    }

    nonisolated private static func request(token: String, plan: String?, rejection: Failure) async -> Result<ClaudeLimits, Failure> {

        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Pillar", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 200 { log.info("usage request finished with HTTP 200") }
            else { log.info("usage request finished with HTTP \(status): \(apiMessage(data), privacy: .public)") }
            switch status {
            case 200:
                guard let limits = ClaudeLimitsParser.limits(from: data, plan: plan) else {
                    return .failure(.unavailable("Unexpected response from Anthropic."))
                }
                return .success(limits)
            case 401, 403: return .failure(rejection)
            case 429:
                let header = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init)
                return .failure(.rateLimited(retryAfter: min(max(header ?? 300, 60), 3600)))
            default: return .failure(.unavailable("Anthropic answered with HTTP \(status)."))
            }
        } catch {
            return .failure(.unavailable("Could not reach Anthropic (\((error as? URLError)?.code.rawValue ?? 0))."))
        }
    }

    /// The `error.message` of an Anthropic error body (never contains credentials), truncated for the log.
    nonisolated private static func apiMessage(_ data: Data) -> String {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = root["error"] as? [String: Any], let message = error["message"] as? String else { return "no message" }
        return String(message.prefix(160))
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
