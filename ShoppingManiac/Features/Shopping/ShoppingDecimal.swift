import Foundation

/// Formats and validates ungrouped amounts and prices in the shopping editor.
nonisolated enum ShoppingDecimal {
    /// Returns editable text without rounding the stored value.
    static func format(_ value: Decimal, locale: Locale = .current) -> String {
        value.formatted(style(for: locale))
    }

    /// Returns a number only if the entire input matches the localized format.
    static func parse(_ text: String, locale: Locale = .current) -> Decimal? {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .wholeMatch(of: style(for: locale))?.output
    }

    /// Supports the full range of negative exponents representable by Decimal.
    private static func style(for locale: Locale) -> Decimal.FormatStyle {
        .number.grouping(.never).precision(.fractionLength(0...128)).locale(locale)
    }
}
