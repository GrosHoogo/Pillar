import Foundation

public struct HTTPRequest: Equatable, Sendable {
    public var method: String
    public var path: String
    /// Header names are lowercased.
    public var headers: [String: String]
    public var body: Data
}

public enum HTTPParseResult: Equatable, Sendable {
    case incomplete
    case invalid(status: Int)
    case complete(HTTPRequest)
}

/// Minimal, strict HTTP/1.1 request parser with hard size limits.
public enum HTTPParser {
    public static let maxHeaderBytes = 16 * 1024
    public static let maxBodyBytes = 64 * 1024

    public static func parse(_ data: Data) -> HTTPParseResult {
        let terminator = Data("\r\n\r\n".utf8)
        guard let end = data.range(of: terminator) else {
            return data.count > maxHeaderBytes ? .invalid(status: 431) : .incomplete
        }
        guard end.lowerBound <= maxHeaderBytes,
              let head = String(data: data[..<end.lowerBound], encoding: .utf8) else { return .invalid(status: 400) }
        var lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.removeFirst().split(separator: " ", omittingEmptySubsequences: false)
        guard requestLine.count == 3, requestLine[2].hasPrefix("HTTP/1."),
              requestLine[1].hasPrefix("/"), !requestLine[1].contains(where: { $0.isWhitespace }) else { return .invalid(status: 400) }

        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":"), colon != line.startIndex else { return .invalid(status: 400) }
            let name = line[..<colon].lowercased()
            guard !name.contains(where: \.isWhitespace) else { return .invalid(status: 400) }
            headers[name] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        if headers["transfer-encoding"] != nil { return .invalid(status: 501) }

        var length = 0
        if let raw = headers["content-length"] {
            guard let n = Int(raw), n >= 0 else { return .invalid(status: 400) }
            guard n <= maxBodyBytes else { return .invalid(status: 413) }
            length = n
        }
        let bodyStart = end.upperBound
        guard data.count - bodyStart >= length else { return .incomplete }
        let path = String(requestLine[1].split(separator: "?", maxSplits: 1)[0])
        return .complete(HTTPRequest(method: String(requestLine[0]).uppercased(), path: path, headers: headers,
                                     body: data[bodyStart..<(bodyStart + length)]))
    }
}

public struct HTTPResponse: Equatable, Sendable {
    public var status: Int
    public var body: Data

    public init(status: Int, json: [String: Any]) {
        self.status = status
        self.body = (try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])) ?? Data("{}".utf8)
    }

    public static func error(_ status: Int, _ message: String) -> HTTPResponse {
        HTTPResponse(status: status, json: ["error": message])
    }

    public func serialized() -> Data {
        let reason: String = [200: "OK", 204: "No Content", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden",
                              404: "Not Found", 405: "Method Not Allowed", 413: "Payload Too Large",
                              429: "Too Many Requests", 431: "Request Header Fields Too Large",
                              501: "Not Implemented"][status] ?? "Error"
        var out = Data("HTTP/1.1 \(status) \(reason)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n".utf8)
        out.append(body)
        return out
    }
}
