# HeicDrop — Design Document

**Date:** 2026-12-31
**Status:** Approved

## Intent & Why

Build a lightweight, turnkey macOS utility (**HeicDrop**) that converts batches of HEIC/HEIF images to JPG via drag-and-drop, writing each JPG next to its source file with the same filename stem, with an optional safe deletion of the source file only after confirmed conversion success.

## Goals

- Drag-and-drop one or many `.heic`/`.heif` files or folders onto the app window or Dock icon to start conversion automatically.
- Write each output file in the same directory as its source with the same stem (`photo.HEIC` -> `photo.jpg`).
- Preserve EXIF metadata, orientation, and color profile via native macOS `ImageIO`.
- Provide a persistent toggle to delete the source file (via macOS Trash) **only** after the `.jpg` has been written and verified readable.
- Include a generated macOS app icon (`.icns`) and build a standalone `HeicDrop.app` bundle.

## Non-Goals & Anti-Goals

- **Non-goals:** Image editing, resizing, format conversions other than HEIC/HEIF -> JPG, App Store sandboxing/notarization, or CLI distribution.
- **Anti-goals:** Silently overwriting an existing `.jpg`; deleting a source file when conversion fails, is skipped, or produces an unreadable file; requiring external runtime dependencies (Python, ImageMagick, Electron).

## Constraints

- **Platform:** macOS 14+ (built and verified on macOS 26.6.2, arm64, Swift 6.4.2).
- **Dependencies:** Apple system frameworks only (`SwiftUI`, `AppKit`, `ImageIO`, `UniformTypeIdentifiers`, `Foundation`).
- **UI Language:** French.
- **Defaults:** `deleteSourceOnSuccess = false`, `jpegQuality = 0.90` (adjustable 50%–100%), both persisted in `UserDefaults`.
- **Collision safety:** If `<stem>.jpg` already exists in the source directory, skip the file and never delete the source.

## Approaches Considered

1. **Native SwiftUI + ImageIO `.app` bundle (Chosen):** Zero external dependencies, instant startup, native HEIC decoding with full EXIF/color preservation, native Dock & window drag-and-drop, clean `.app` packaging with `.icns` icon.
2. **Electron / Tauri web app:** Unnecessarily heavy (~100 MB+ bundle or Rust/Node toolchains) for a small native drag-and-drop utility.
3. **Python / AppleScript / Automator wrapper:** Fragile UX, poor progress reporting and icon/Dock integration, external runtime dependencies.

## Builder Decisions

- Package structure: SwiftPM with `HeicDropCore` (testable conversion & discovery library), `HeicDrop` (SwiftUI app), and `HeicDropCoreTests` (`XCTest`).
- Atomic write & verification: write to a sibling temporary file, verify readability via `ImageIO`, atomically move to `<stem>.jpg`, then trash source if enabled.
- Packaging script (`scripts/build-app.sh`) assembles and ad-hoc signs `build/HeicDrop.app`.
