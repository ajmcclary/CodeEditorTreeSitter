// swift-tools-version: 6.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

/// CodeEditorTreeSitter Package Configuration
///
/// A Tree-sitter-backed syntax-highlighting provider for CodeEditorKit's
/// view-free `CodeEditorHighlightingCore` contracts.
///
/// ## Why a separate package
///
/// `TreeSitterHighlightProvider` implements `HighlightRangeProviding` on top of
/// TreeSitterKit's grammar graph (SwiftTreeSitter + ~14 pinned C grammars).
/// Keeping it out of CodeEditorKit means ordinary CodeEditor consumers do
/// not resolve or compile that grammar dependency graph — only apps that opt
/// into tree-sitter highlighting depend on this package.
///
/// ## Requirements
///
/// - **Swift**: 6.3 or later (Swift 6 language mode, strict concurrency).
/// - **Platforms** (mirrors CodeEditorKit): macOS 15.0+. No iOS.
///
/// ## Dependency pinning (deliberate — see README)
///
/// - `CodeEditorKit` is consumed by **version**
///   (`.upToNextMinor(from: "0.1.0-beta.19")`): its former branch-pinned
///   swift-snapshot-testing fork dependency was replaced by an upstream
///   version pin, so SwiftPM now resolves it through a stable-version
///   requirement. `0.1.0-beta.15` is the first tag with
///   `HighlightProviderDeclined` (thrown over the size limit) and the
///   editor's re-query of a provider's `CancellationError`;
///   `0.1.0-beta.19` is the first with the macOS 15 floor. Tags before
///   `0.1.0-beta.6` were published as `CodeEditorPlugin` /
///   `codeeditorplugin`, a different SwiftPM identity.
/// - `TreeSitterKit` is a normal semver dep since 0.2.0 (its grammars are
///   vendored at documented revisions, so the package no longer carries
///   revision-pinned dependencies). `0.3.1` is the first tag that evaluates
///   highlight-query predicates; `0.3.3` is the first with a macOS floor at
///   or below this package's.
/// - `LanguageKit` is a normal semver dep (`0.2.1` for the same reason).
///
/// SwiftPM rejects a dependency whose platform floor is above the consumer's,
/// so each lower bound names the first release that fits under macOS 15.
///
/// Everything is consumed by URL — no `.package(path:)` — so the package
/// builds standalone from a fresh clone.

import Foundation
import PackageDescription

/// A first-party dependency. Beside a checkout of the dependency (both packages
/// checked out as git submodules of one repository, in one directory) this is
/// that checkout, so a build that also names it by path sees one location for
/// the package. Anywhere else (a clone of this repository alone, or this
/// package resolved by URL) it is the published release. Set
/// `KIT_DEPENDENCIES=url` to get the release in either case.
func firstParty(_ directory: String, _ release: Package.Dependency) -> Package.Dependency {
    let here = Context.packageDirectory
    let files = FileManager.default
    guard ProcessInfo.processInfo.environment["KIT_DEPENDENCIES"] != "url",
          files.fileExists(atPath: "\(here)/../../.gitmodules"),
          files.fileExists(atPath: "\(here)/../\(directory)/Package.swift")
    else { return release }
    return .package(path: "../\(directory)")
}

let swiftSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableExperimentalFeature("StrictConcurrency")
]

let package = Package(
    name: "CodeEditorTreeSitter",
    // macOS ONLY. The former `.iOS("26.0")` is retired, not merely raised: this
    // package implements CodeEditorKit's CodeEditorHighlightingCore contracts,
    // and CodeEditorKit 0.1.0-beta.7 dropped its own iOS declaration because
    // its CodeEditorWorkspace shim re-exports WorkspaceKit, whose
    // FileSystemService uses the FSEvents C API unguarded (FSEvents does not
    // exist on iOS). A dependent cannot claim a platform its dependency
    // cannot build for. Restoring iOS here requires platform-gating
    // WorkspaceKit's WorkspaceFileSystem target first.
    //
    // macOS 15 mirrors CodeEditorKit 0.1.0-beta.19; it was 27 before 0.2.3.
    platforms: [.macOS(.v15)],
    products: [
        .library(
            name: "CodeEditorTreeSitter",
            targets: ["CodeEditorTreeSitter"]
        )
    ],
    dependencies: [
        // Consumed by version: CodeEditorKit's dependencies are all
        // version-pinned (the swift-snapshot-testing fork was replaced by an
        // upstream version pin), so SwiftPM resolves it by a stable-version
        // requirement.
        firstParty(
            "CodeEditorKit",
            .package(url: "https://github.com/ajmcclary/CodeEditorKit.git", .upToNextMinor(from: "0.1.0-beta.19"))
        ),
        firstParty(
            "TreeSitterKit",
            .package(url: "https://github.com/ajmcclary/TreeSitterKit.git", .upToNextMinor(from: "0.3.3"))
        ),
        firstParty(
            "LanguageKit",
            .package(url: "https://github.com/ajmcclary/LanguageKit.git", .upToNextMinor(from: "0.2.1"))
        )
    ],
    targets: [
        .target(
            name: "CodeEditorTreeSitter",
            dependencies: [
                .product(name: "CodeEditorHighlightingCore", package: "CodeEditorKit"),
                .product(name: "TreeSitterCore", package: "TreeSitterKit"),
                .product(name: "TreeSitterStandardLanguages", package: "TreeSitterKit"),
                .product(name: "LanguageKit", package: "LanguageKit")
            ],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "CodeEditorTreeSitterTests",
            dependencies: [
                "CodeEditorTreeSitter",
                .product(name: "CodeEditorHighlightingCore", package: "CodeEditorKit"),
                .product(name: "TreeSitterCore", package: "TreeSitterKit"),
                .product(name: "TreeSitterStandardLanguages", package: "TreeSitterKit"),
                .product(name: "TreeSitterTestSupport", package: "TreeSitterKit"),
                .product(name: "LanguageKit", package: "LanguageKit")
            ],
            swiftSettings: swiftSettings
        )
    ]
)
