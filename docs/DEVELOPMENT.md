# Development

> How to clone this repository and actually build and test it. Every command below exists in `scripts/` or `.github/workflows/`.

## Development Environment

| Piece | Requirement |
| --- | --- |
| macOS + Xcode | Required for building the iOS app, running native Swift tests, simulator renders, and IPA builds |
| Python 3 | Used by `scripts/verify-ipa.py` and `releases/test_publish_release.py` |

This is a **pure native SwiftUI / Xcode project** with zero third-party packages — no Node.js, CocoaPods, or Swift Package Manager dependencies are required.

## Project Setup

```sh
git clone https://github.com/chengxiaomingcxm/us-stock-ledger.git
cd us-stock-ledger
open ios/App/App.xcodeproj
```

Select an iPhone simulator or your own device in Xcode and run. The bundle identifier is `com.personal.stockledger`.

On Windows, you can optionally enable the tracked pre-commit hygiene hook:

```sh
git config core.hooksPath scripts/hooks
```

## Run Tests

```sh
bash scripts/test-native.sh              # macOS — native Swift suites (452 fixed assertions)
bash scripts/test-calendar-rendering.sh  # macOS — renders the calendar on a simulator
bash scripts/test-screenshots.sh         # macOS — renders all README screenshots
python3 releases/test_publish_release.py # cross-platform — release manifest check
```

The native number is quoted as **fixed assertions**. The harness prints `PASS: N assertions; … main actor heartbeats: K`, and `N` includes one assertion per heartbeat of the 25,000-close reload loop, so `N` moves with machine speed.

`test-native.sh` compiles `tests/native/*.swift` together with the app sources through `swiftc`. It uses an **explicit file list**, and the native Swift test files live outside the Xcode project, so:

- adding a **new app source file** requires registering it in `ios/App/App.xcodeproj/project.pbxproj` in **four** places (`PBXBuildFile`, `PBXFileReference`, its `PBXGroup`, and the `PBXSourcesBuildPhase`) **and** adding it to the `swiftc` list in `scripts/test-native.sh`;
- adding a **new native test file** requires adding it to `NativeTests.swift` and to the `swiftc` list in `scripts/test-native.sh` (no Xcode registration needed).

Skipping the `test-native.sh` list gives a misleading failure mode: the suite compiles what it knows about, prints a pass, and CI later fails on `cannot find 'X' in scope`.

The simulator scripts expect an available `iPhone 17` simulator and enforce blank-render guards: a missing, tiny, or empty-state PNG fails the run.

## Build Unsigned IPA

```sh
bash scripts/build-unsigned-ios.sh
python3 scripts/verify-ipa.py build/StockLedger-unsigned.ipa
```

`build-unsigned-ios.sh` compiles the Release arm64 app with `xcodebuild` and packages `build/StockLedger-unsigned.ipa` alongside its `.sha256` checksum. `scripts/verify-ipa.py` verifies the Mach-O ARM64 binary, bundle ID, `PrivacyInfo.xcprivacy`, and checksum.

## CI Workflows

- `.github/workflows/build-ios.yml` (`macos-26`): runs `scripts/test-native.sh`, simulator calendar & screenshot renders, builds `StockLedger-unsigned.ipa`, and validates it with `scripts/verify-ipa.py`.
- `.github/workflows/checks.yml` (`ubuntu-latest`): validates `ios/App/App/Info.plist` XML and runs `releases/test_publish_release.py`.
- Markdown-only commits (`**/*.md`) skip both workflows.

## Local Hygiene Gate (Windows)

```sh
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/verify.ps1
```

Checks that `git` is available, no build artifacts or secrets are tracked, `Info.plist` XML is well-formed, and `releases/test_publish_release.py` passes.
