using System.Globalization;

namespace Pillar.Core.Palette;

/// <summary>Small, safe arithmetic evaluator: no scripting engine and no code execution.</summary>
public static class Calculator
{
    public static double? Evaluate(string input)
    {
        // "2 3" must not silently become 23.
        for (var i = 0; i < input.Length; i++)
        {
            if (!char.IsWhiteSpace(input[i])) continue;
            var before = input[..i].LastOrDefault(c => !char.IsWhiteSpace(c));
            var after = input[(i + 1)..].FirstOrDefault(c => !char.IsWhiteSpace(c));
            if ((char.IsDigit(before) || before == '.') && (char.IsDigit(after) || after == '.')) return null;
        }
        var cleaned = new string(input.Replace('×', '*').Replace('÷', '/').Replace(',', '.').ToLowerInvariant().Where(c => !char.IsWhiteSpace(c)).ToArray());
        var p = new Parser(cleaned);
        var v = p.ParseExpression();
        return v is { } value && p.AtEnd && double.IsFinite(value) ? value : null;
    }

    /// <summary>True if the text looks like a calculation rather than a bare number or word.</summary>
    public static bool LooksLikeExpression(string input)
    {
        var s = input.Trim();
        if (!s.Any(char.IsDigit)) return false;
        return s.Skip(1).Any(c => "+-*/^%×÷(".Contains(c)) || s.Contains('(');
    }

    public static string Format(double value) =>
        value == Math.Round(value) && Math.Abs(value) < 1e15 ? ((long)value).ToString(CultureInfo.InvariantCulture)
            : value.ToString("G10", CultureInfo.InvariantCulture);

    private sealed class Parser
    {
        private readonly string _s;
        private int _i;
        public Parser(string s) => _s = s;
        public bool AtEnd => _i >= _s.Length;
        private char? Peek() => _i < _s.Length ? _s[_i] : null;

        public double? ParseExpression()
        {
            if (ParseTerm() is not { } left) return null;
            while (Peek() is '+' or '-')
            {
                var op = _s[_i++];
                if (ParseTerm() is not { } right) return null;
                left = op == '+' ? left + right : left - right;
            }
            return left;
        }

        private double? ParseTerm()
        {
            if (ParsePower() is not { } left) return null;
            while (Peek() is '*' or '/' or '%')
            {
                var op = _s[_i++];
                if (ParsePower() is not { } right) return null;
                switch (op)
                {
                    case '*': left *= right; break;
                    case '/': if (right == 0) return null; left /= right; break;
                    default: if (right == 0) return null; left %= right; break;
                }
            }
            return left;
        }

        private double? ParsePower()
        {
            if (ParseUnary() is not { } b) return null;
            if (Peek() != '^') return b;
            _i++;
            return ParsePower() is { } e ? Math.Pow(b, e) : null;
        }

        private double? ParseUnary()
        {
            if (Peek() == '-') { _i++; return -ParseUnary(); }
            if (Peek() == '+') { _i++; return ParseUnary(); }
            return ParsePrimary();
        }

        private double? ParsePrimary()
        {
            if (Peek() is not { } c) return null;
            if (c == '(')
            {
                _i++;
                if (ParseExpression() is not { } v || Peek() != ')') return null;
                _i++;
                return v;
            }
            if (char.IsDigit(c) || c == '.')
            {
                var start = _i;
                while (Peek() is { } d && (char.IsDigit(d) || d == '.')) _i++;
                return double.TryParse(_s[start.._i], NumberStyles.Float, CultureInfo.InvariantCulture, out var n) ? n : null;
            }
            if (char.IsLetter(c))
            {
                var start = _i;
                while (Peek() is { } d && char.IsLetter(d)) _i++;
                var name = _s[start.._i];
                if (name == "pi") return Math.PI;
                if (name == "e") return Math.E;
                if (Peek() != '(') return null;
                _i++;
                if (ParseExpression() is not { } arg || Peek() != ')') return null;
                _i++;
                return name switch
                {
                    "sqrt" => arg >= 0 ? Math.Sqrt(arg) : null,
                    "sin" => Math.Sin(arg), "cos" => Math.Cos(arg), "tan" => Math.Tan(arg),
                    "ln" => arg > 0 ? Math.Log(arg) : null,
                    "log" => arg > 0 ? Math.Log10(arg) : null,
                    "abs" => Math.Abs(arg),
                    "round" => Math.Round(arg, MidpointRounding.AwayFromZero),
                    _ => null,
                };
            }
            return null;
        }
    }
}
