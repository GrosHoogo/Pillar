namespace Pillar.Core.Palette;

/// <summary>Subsequence fuzzy matching with bonuses for prefixes, word starts and consecutive runs.</summary>
public static class FuzzyMatcher
{
    /// <summary>Higher is better; null when the query is not a subsequence of the candidate.</summary>
    public static int? Score(string query, string candidate)
    {
        var q = new string(query.ToLowerInvariant().Where(c => !char.IsWhiteSpace(c)).ToArray());
        if (q.Length == 0) return 0;
        var lower = candidate.ToLowerInvariant();
        int score = 0, qi = 0, run = 0, last = -2;
        for (var i = 0; i < lower.Length && qi < q.Length; i++)
        {
            if (lower[i] != q[qi]) continue;
            var bonus = 10;
            if (i == 0) bonus += 25;
            else if (!char.IsLetterOrDigit(candidate[i - 1])) bonus += 15;
            else if (char.IsLower(candidate[i - 1]) && char.IsUpper(candidate[i])) bonus += 10;
            if (i == last + 1) { run++; bonus += 8 * run; } else run = 0;
            score += bonus;
            last = i;
            qi++;
        }
        if (qi != q.Length) return null;
        score -= lower.Length - q.Length;                 // prefer tighter candidates
        if (lower.StartsWith(q, StringComparison.Ordinal)) score += 40;
        return score;
    }
}
