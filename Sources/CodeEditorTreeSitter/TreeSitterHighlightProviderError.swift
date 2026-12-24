import Foundation
import LanguageKit

/// Errors thrown while constructing a ``TreeSitterHighlightProvider``.
public enum TreeSitterHighlightProviderError: Error, Hashable, Sendable, LocalizedError {
    /// The requested language has no tree-sitter highlight support in the
    /// backing parser (no registration, or a registration without a highlight
    /// query). Thrown from the provider initializers so an unsupported
    /// language fails fast at construction rather than silently producing no
    /// highlights at query time.
    ///
    /// The associated value is the language that was requested. Handle this
    /// by leaving the editor on its built-in highlighter; retrying with the
    /// same parser cannot succeed.
    case unsupportedLanguage(LanguageID)

    /// An English description naming the language, for logs and diagnostics.
    public var errorDescription: String? {
        switch self {
        case .unsupportedLanguage(let language):
            return "No tree-sitter highlight support for language: \(language.rawValue)"
        }
    }
}
