import CodeEditorHighlightingCore
import CodeEditorTreeSitter
import LanguageKit
import Testing

/// Runs the README "Usage" example with ordinary public imports (no
/// `@testable`). Keep the calls and expected values in step with the README.
@Suite struct HighlightUsageExampleTests {
    @Test func standardProviderReportsUTF16RangesAfterMultibyteText() async throws {
        let provider = try TreeSitterHighlightProvider.standard(languageID: .swift)

        let document = HighlightDocumentSnapshot(
            text: "let wave = \"👋🏽\"\nfunc greet() {}",
            languageID: "swift"
        )
        let tokens = try await provider.highlights(
            in: HighlightRange(location: 0, length: document.utf16Length),
            of: document
        )

        // 18 is the UTF-16 offset; the `Character` offset is 15 and the UTF-8
        // offset is 22, so a unit mix-up cannot pass.
        let keyword = try #require(tokens.first { $0.text == "func" })
        #expect(keyword.tokenType == "keyword")
        #expect(keyword.range == HighlightRange(location: 18, length: 4))
    }

    @Test func captureMappingIsUsableOnItsOwn() {
        #expect(HighlightCaptureMapping.tokenType(forCapture: "function.builtin") == "function")
        #expect(HighlightCaptureMapping.tokenType(forCapture: "vendor.widget") == "identifier")
        #expect(HighlightCaptureMapping.tokenType(forCapture: "spell") == nil)
    }
}
