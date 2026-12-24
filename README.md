# CodeEditorTreeSitter

A Tree-sitter-backed syntax-highlighting provider for
[CodeEditorKit](https://github.com/ajmcclary/CodeEditorKit)'s view-free
`CodeEditorHighlightingCore` contracts.

`TreeSitterHighlightProvider` conforms to CodeEditorKit's
`HighlightRangeProviding` protocol and produces `HighlightToken`s by parsing a
document with [TreeSitterKit](https://github.com/ajmcclary/TreeSitterKit)'s
`SyntaxParser`, running the language's highlight query, and mapping tree-sitter
capture names to the editor's token-type vocabulary.

## Why a separate package

`HighlightRangeProviding` was deliberately designed as a Sendable, view-free,
value-oriented seam so that an external tree-sitter adapter could implement it
without depending on the editor surface. TreeSitterKit pulls in SwiftTreeSitter
and ~14 pinned C grammar packages. Keeping this adapter in its own package means
ordinary CodeEditor consumers never resolve or compile that grammar dependency
graph — only apps that opt into tree-sitter highlighting depend on
`CodeEditorTreeSitter`.

## Requirements

- Swift 6.3+ (Swift 6 language mode, strict concurrency)
- macOS 15.0+ (mirrors CodeEditorKit, which declares no iOS)

## CI status

The dependency repositories (CodeEditorKit, TreeSitterKit, LanguageKit,
DesignKit) are private, and the runner's default `GITHUB_TOKEN` is scoped
to this repository only — so the workflow authenticates SwiftPM's git
clones with a read-scoped fine-grained PAT stored as the
`WORKSPACE_READ_PAT` repository secret (an `insteadOf` rewrite for
`github.com/ajmcclary`). If that secret is missing (e.g. on a fork), the
dependency clones fail; local `swift build` / `swift test` are unaffected
because your own git credentials have access.

## Installation

Add to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/ajmcclary/CodeEditorTreeSitter.git", .upToNextMinor(from: "0.2.3"))
]
```

`CodeEditorTreeSitter` itself consumes its dependencies as follows (and any
package depending on it inherits these resolution rules):

```swift
// CodeEditorKit: by version. 0.1.0-beta.15 is a prerelease identifier, so
// the lower bound names it explicitly (SwiftPM only resolves prerelease tags
// when the requirement's lower bound is itself a prerelease). beta.15 is the
// first tag with HighlightProviderDeclined; beta.19 is the first with the
// macOS 15 floor. Tags before beta.6 are CodeEditorPlugin, i.e. a different
// SwiftPM identity.
.package(url: "https://github.com/ajmcclary/CodeEditorKit.git", .upToNextMinor(from: "0.1.0-beta.19")),

// TreeSitterKit: normal semver since 0.2.0 (grammars are vendored at
// documented revisions, so the package has no revision-pinned deps). 0.3.1
// is the first tag that evaluates highlight-query predicates; 0.3.3 is the
// first with a macOS floor at or below this package's.
.package(url: "https://github.com/ajmcclary/TreeSitterKit.git", .upToNextMinor(from: "0.3.3")),

// LanguageKit: ordinary semver. 0.2.1 is the first with a macOS 14 floor.
.package(url: "https://github.com/ajmcclary/LanguageKit.git", .upToNextMinor(from: "0.2.1"))
```

## Usage

```swift
import CodeEditorTreeSitter
import CodeEditorHighlightingCore
import LanguageKit

// Build a provider for a language backed by the standard grammar set.
let provider = try TreeSitterHighlightProvider.standard(languageID: .swift)

let document = HighlightDocumentSnapshot(
    text: "let wave = \"👋🏽\"\nfunc greet() {}",
    languageID: "swift"
)
let tokens = try await provider.highlights(
    in: HighlightRange(location: 0, length: document.utf16Length),
    of: document
)

let keyword = tokens.first { $0.text == "func" }
// keyword?.tokenType == "keyword" (the query captures it as `keyword.function`)
// keyword?.range == HighlightRange(location: 18, length: 4)

// The capture-name mapping is also available on its own:
HighlightCaptureMapping.tokenType(forCapture: "function.builtin") // "function"
HighlightCaptureMapping.tokenType(forCapture: "vendor.widget")    // "identifier" (fallback)
HighlightCaptureMapping.tokenType(forCapture: "spell")            // nil (no token)
```

Ranges count UTF-16 code units from the start of the document, like `NSRange`.
`👋🏽` is one `Character` but four UTF-16 units, so `func` starts at 18, not 15.
Tokens can overlap, and one span can carry several token types.

An editor drives the same provider in a pull loop: `prepare(for:)` once per
document, `highlights(in:of:)` per visible range, and `invalidate(for:in:)`
after each edit.

The 14 supported languages are TreeSitterKit's standard set: `swift`, `python`,
`javascript`, `typescript`, `tsx`, `c`, `cpp`, `csharp`, `go`, `java`, `rust`,
`dart`, `php`, `ruby`. Constructing a provider for any other language throws
`TreeSitterHighlightProviderError.unsupportedLanguage`. The provider parses
every document as the language it was built for and does not check the
snapshot's `languageID`.

To back a provider with a custom parser (custom input-size limits or a subset
of languages), use `init(languageID:parser:)` with your own
`SyntaxParser`.

### Use with CodeEditorView / SwiftUI

CodeEditorKit exposes a public injection seam that installs a
`HighlightRangeProviding` as the editor's **primary** highlight source (replacing
the built-in regex/SwiftSyntax highlighter). Pick whichever entry point fits:

```swift
import CodeEditorTreeSitter
import CodeEditorSwiftUI
import LanguageKit

let provider = try TreeSitterHighlightProvider.standard(languageID: .swift)

// SwiftUI modifier
CodeEditor(text: $code)
    .codeEditorHighlightProvider(provider)

// …or via an EditorController
controller.setExternalHighlightProvider(provider)

// …or directly on the AppKit/UIKit view
codeEditorView.setExternalHighlightProvider(provider)
```

The provider only paints once the editor's range-store pipeline is enabled:

```swift
config.performance.usesRangeBasedHighlighting = true
config.display.useRangeStoreHighlighting = true
```

## Token-type mapping

`HighlightToken.tokenType` is a raw string. The provider emits the raw values of
CodeEditorKit's internal `TokenType` enum, so the editor's highlight bridge
(`TokenType(rawValue:) ?? .identifier`) styles the tokens directly. The mapping
(`HighlightCaptureMapping.tokenType(forCapture:)`) is total. It tries the full
capture name first, then the segment before the first `.`, then the fallback:

| Tree-sitter capture (base or full)                          | Token type    |
|-------------------------------------------------------------|---------------|
| `keyword`, `conditional`, `repeat`, `include`, `label`, `boolean`, `constant*` | `keyword`     |
| `comment*`                                                  | `comment`     |
| `string*`, `escape*`, `character`                           | `string`      |
| `number`, `float`                                           | `number`      |
| `type*`, `constructor`, `module`, `namespace`, `reference*`, `definition.class/interface/module` | `type` |
| `function*`, `method`, `definition.function/method`         | `function`    |
| `property*`, `field`                                        | `property`    |
| `operator`, `keyword.operator`                              | `operator`    |
| `punctuation*`, `delimiter`, `bracket`                      | `punctuation` |
| `attribute*`, `preprocessor`                                | `preprocessor`|
| `variable*`, `parameter`, `identifier*`, `local*`, `embedded` | `identifier`  |
| **any unrecognized name**                                   | `identifier` (fallback) |
| `none`, `spell`                                             | *dropped (no token)* |

`@none` and `@spell` are dropped because they carry no syntax-color intent
(`@none` is tree-sitter's "no highlight" marker; `@spell` marks prose for
spell-checking). Every other unrecognized capture falls back to `identifier` —
the same fallback the editor bridge uses — so nothing is silently lost.

## Invalidation semantics

`invalidate(for:in:)` returns a whole-document invalidation
(`HighlightInvalidation.everything(length:)`), and drops a queued parse of the
pre-edit text when the edit carries `previousText`. This is the simplest
correct behavior the contract supports: after any edit, the next parse
re-tokenizes the whole document. The contract lets the editor re-query only the
intersection of the invalidation with the visible viewport, so over-reporting
is safe. Incremental tree-editing (re-highlighting only the edited span) is
intentionally out of scope for v1.

## Caching, scheduling and the size limit

One provider can serve every open document of its language. Token lists are
cached by exact document text in a small least-recently-used cache (eight
texts), so documents sharing a provider do not evict each other. Parses run
one at a time; concurrent requests for the same text share one parse. A queued
parse is dropped when all its requests are cancelled or an edit supersedes its
text, and those requests throw `CancellationError`.

A document over the parser's highlight limits (5,000 lines with the standard
limits) is never parsed: `highlights(in:of:)` throws
`HighlightProviderDeclined`, and the editor highlights that document with its
built-in highlighter instead (CodeEditorKit 0.1.0-beta.15 or later). The editor
keeps asking, so a document edited back under the limit returns to this
provider. `exceedsHighlightLimits(_:)` answers the same question up front.

## License

MIT.
