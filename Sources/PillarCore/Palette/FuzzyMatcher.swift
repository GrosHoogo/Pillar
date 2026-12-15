import Foundation

/// Subsequence fuzzy matching with bonuses for prefixes, word starts and consecutive runs.
public enum FuzzyMatcher {
    /// Higher is better; `nil` when the query is not a subsequence of the candidate.
    public static func score(query: String, candidate: String) -> Int? {
        let q = Array(query.lowercased().filter { !$0.isWhitespace })
        guard !q.isEmpty else { return 0 }
        let original = Array(candidate)
        let c = original.map { Character($0.lowercased()) }
        var score = 0, qi = 0, run = 0, lastMatch = -2
        for (i, ch) in c.enumerated() where qi < q.count && ch == q[qi] {
            var bonus = 10
            if i == 0 { bonus += 25 }
            else if !original[i - 1].isLetter && !original[i - 1].isNumber { bonus += 15 }
            else if original[i - 1].isLowercase && original[i].isUppercase { bonus += 10 }
            if i == lastMatch + 1 { run += 1; bonus += 8 * run } else { run = 0 }
            score += bonus
            lastMatch = i
            qi += 1
        }
        guard qi == q.count else { return nil }
        score -= (c.count - q.count) // prefer tighter candidates
        if c.starts(with: q) { score += 40 }
        return score
    }
}
