import Foundation

nonisolated enum TextCleanup {
    /// Undo iOS "smart punctuation" in typed code (curly quotes, en/em dashes)
    /// and trim surrounding blank lines, keeping indentation intact.
    static func code(_ text: String) -> String {
        var result = text
        for (smart, plain) in [("\u{201C}", "\""), ("\u{201D}", "\""), ("\u{2018}", "'"), ("\u{2019}", "'"),
                               ("\u{2014}", "--"), ("\u{2013}", "-"), ("\u{2026}", "...")] {
            result = result.replacingOccurrences(of: smart, with: plain)
        }
        return result.trimmingCharacters(in: .newlines).replacingOccurrences(of: "\t", with: "    ")
    }
}
