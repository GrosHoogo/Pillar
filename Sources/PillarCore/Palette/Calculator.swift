import Foundation

/// Small, safe arithmetic evaluator (no `NSExpression`, no code execution).
public enum Calculator {
    public static func evaluate(_ input: String) -> Double? {
        // "2 3" must not silently become 23.
        let raw = Array(input)
        for i in raw.indices where raw[i].isWhitespace {
            if let before = raw[..<i].last(where: { !$0.isWhitespace }), let after = raw[(i + 1)...].first(where: { !$0.isWhitespace }),
               (before.isNumber || before == ".") && (after.isNumber || after == ".") { return nil }
        }
        var p = Parser(Array(input
            .replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: ",", with: ".")
            .lowercased().filter { !$0.isWhitespace }))
        guard let v = p.parseExpression(), p.atEnd, v.isFinite else { return nil }
        return v
    }

    /// True if the text looks like a calculation rather than a bare number or word.
    public static func looksLikeExpression(_ input: String) -> Bool {
        let s = input.trimmingCharacters(in: .whitespaces)
        guard s.contains(where: \.isNumber) else { return false }
        return s.dropFirst().contains(where: { "+-*/^%×÷(".contains($0) }) || s.contains("(")
    }

    public static func format(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        return String(format: "%.10g", value)
    }

    private struct Parser {
        let chars: [Character]
        var i = 0
        init(_ chars: [Character]) { self.chars = chars }
        var atEnd: Bool { i >= chars.count }
        func peek() -> Character? { i < chars.count ? chars[i] : nil }

        mutating func parseExpression() -> Double? {
            guard var left = parseTerm() else { return nil }
            while let c = peek(), c == "+" || c == "-" {
                i += 1
                guard let right = parseTerm() else { return nil }
                left = c == "+" ? left + right : left - right
            }
            return left
        }

        mutating func parseTerm() -> Double? {
            guard var left = parsePower() else { return nil }
            while let c = peek(), c == "*" || c == "/" || c == "%" {
                i += 1
                guard let right = parsePower() else { return nil }
                switch c {
                case "*": left *= right
                case "/": guard right != 0 else { return nil }; left /= right
                default: guard right != 0 else { return nil }; left = left.truncatingRemainder(dividingBy: right)
                }
            }
            return left
        }

        mutating func parsePower() -> Double? {
            guard let base = parseUnary() else { return nil }
            if peek() == "^" {
                i += 1
                guard let exp = parsePower() else { return nil }
                return pow(base, exp)
            }
            return base
        }

        mutating func parseUnary() -> Double? {
            if peek() == "-" { i += 1; return parseUnary().map { -$0 } }
            if peek() == "+" { i += 1; return parseUnary() }
            return parsePrimary()
        }

        mutating func parsePrimary() -> Double? {
            guard let c = peek() else { return nil }
            if c == "(" {
                i += 1
                guard let v = parseExpression(), peek() == ")" else { return nil }
                i += 1
                return v
            }
            if c.isNumber || c == "." {
                let start = i
                while let d = peek(), d.isNumber || d == "." { i += 1 }
                return Double(String(chars[start..<i]))
            }
            if c.isLetter {
                let start = i
                while let d = peek(), d.isLetter { i += 1 }
                let name = String(chars[start..<i])
                switch name {
                case "pi": return Double.pi
                case "e": return M_E
                default:
                    guard peek() == "(" else { return nil }
                    i += 1
                    guard let arg = parseExpression(), peek() == ")" else { return nil }
                    i += 1
                    switch name {
                    case "sqrt": return arg >= 0 ? sqrt(arg) : nil
                    case "sin": return sin(arg)
                    case "cos": return cos(arg)
                    case "tan": return tan(arg)
                    case "ln": return arg > 0 ? log(arg) : nil
                    case "log": return arg > 0 ? log10(arg) : nil
                    case "abs": return abs(arg)
                    case "round": return arg.rounded()
                    default: return nil
                    }
                }
            }
            return nil
        }
    }
}
