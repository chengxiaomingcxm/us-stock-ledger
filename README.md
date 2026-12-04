# US Stock Ledger

> A privacy-first portfolio tracking application for recording U.S. stock transactions, monitoring investment performance, and managing portfolio data locally.

<p align="center">
  <img src="docs/screenshots/holdings.png" width="330" alt="US Stock Ledger — holdings dashboard: today's P&L, holdings value, return breakdown and positions">
</p>

A native SwiftUI app for iPhone. No account, no cloud sync, no analytics: your ledger is one JSON file inside the app's own `Documents` folder, and quote API keys live in the iOS Keychain.

**Current version: native 1.2.0** — iOS 16+. Download the verified unsigned IPA, checksum and upgrade notes from the [1.2.0 Release](https://github.com/chengxiaomingcxm/us-stock-ledger/releases/tag/native-v1.2.0). The ledger format is `format: 2`, the stable data baseline since 1.0; the retired web app's version numbers, tags and release notes are kept separate from the native line.

> **中文版见 [README.zh-Hans.md](README.zh-Hans.md)。** / Chinese version: [README.zh-Hans.md](README.zh-Hans.md).

## Demo Video

A short walkthrough: the sample ledger (holdings, returns, daily-return calendar, trades), the HSBC investment-statement import — PDF selection → parser → import preview — and settings.

https://github.com/user-attachments/assets/74133eae-a0a3-4f36-99aa-370a8caa8923

All portfolio data and the HSBC investment statement shown in this demo are synthetic and contain no real customer or account information.

## Features

Broker apps answer "what do I hold?". This one answers the questions an individual investor actually asks:

- **What did I actually pay?** Weighted-average cost across many buys, with fees included.
- **What have I really made?** Realized gains, open gains, dividends (net of withholding) and account fees — kept apart, so deposits and withdrawals are never mistaken for profit.
- **What changed today — and every day since?** Today's P&L against the previous close, a daily-returns calendar, and a cumulative-return curve.
- **Does it match the broker?** Import trade/cash CSVs or HSBC investment-statement PDFs, with a preview before anything is written, so duplicates never sneak in.
- **Where is my cash?** Opening balance, deposits, withdrawals, dividends and fees, with buy/sell cash flow reconciled automatically.

What that means in the app:

- US stocks and ETFs in USD, with fees and notes.
- Holdings: average cost, realized and unrealized return, current value, **portfolio mix bar, per-position weight, multi-mode sorting** (by value, P&L, return % or symbol), quote source and quote age.
- Today's P&L: previous close + current price + today's trades and fees. Shows "waiting for data" instead of a fake zero when a quote is missing.
- Trades: side filter, search, and collapsible date range & summary details so recent fills stay front and center.
- Cash ledger: opening balance, deposits, withdrawals, grouped cash dividends (with tax) and account fees.
- Daily-return calendar (amount / percentage toggle) and cumulative-return curve (weekly axis marks and a zero line).
- Historical closes prefer Tiingo when configured, with Yahoo and Nasdaq fallbacks; optional Tiingo IEX reference quotes can also value current holdings.
- Statement import with preview and confirmation: broker trade/cash CSVs and HSBC investment-statement PDFs (PDFKit).
- Backup and restore as a local JSON file, with an export reminder after 30 days.
- Light/dark mode, "green up / red up" color schemes, localized app display name (`Stock Ledger` / `持仓账本`), Dynamic Type and VoiceOver support.
- **Settings**: Display (language, appearance, gain color), Market data (quotes), Data (import & export, backup & restore, ledger info) and Support (demo, help, about) — the home page holds categories and entry points only.
- **Demo Mode & First-Run Onboarding**: an isolated sample ledger you can launch from the welcome screen or Settings and exit at any time — it never touches your own data.

## Screenshots

Eight screens, rendered on an iPhone simulator from the built-in demo ledger (English UI):

| Holdings & Portfolio Mix | Trades | Returns & Cash | Cash Dividends |
| --- | --- | --- | --- |
| ![Holdings](docs/screenshots/holdings.png) | ![Trades](docs/screenshots/trades.png) | ![Returns](docs/screenshots/returns.png) | ![Dividends](docs/screenshots/dividends.png) |

| Calendar (Amount) | Calendar (Percentage) | Broker CSV Import | Settings |
| --- | --- | --- | --- |
| ![Calendar](docs/screenshots/calendar.png) | ![Calendar Percent](docs/screenshots/calendar-percent.png) | ![Import](docs/screenshots/import.png) | ![Settings](docs/screenshots/settings.png) |

## Demo

No sign-up and no data required. Open **Settings → Support → Demo** and tap **Try demo ledger** to explore a sample portfolio (trades, dividends, fees and an opening balance); tap **Exit demo mode** when you are ready to enter your own numbers. Demo Mode is isolated: it lives in memory only and never writes into your real ledger.

The demo video is at the top of this README: [Demo Video](#demo-video).

## Architecture

Four layers, one direction. SwiftUI views never calculate anything themselves: they render a derived snapshot that `Engine` computed from the ledger, and every write goes back through `AppState` into a single JSON file.

```mermaid
flowchart TD
    UI["SwiftUI views<br/>RootView · HoldingsView · TradesView<br/>InsightsView · SettingsView · ImportView"]
    State["AppState (ObservableObject)<br/>owns the Ledger, publishes changes"]
    Engine["Engine — pure calculation<br/>cost basis · realized / unrealized<br/>cash totals · today's P&L · daily returns"]
    Store["LedgerStore — persistence<br/>Documents/ledger-v2.json"]
    Quotes["MarketDataService → MarketDataProvider<br/>Tiingo IEX · QuoteService history fallbacks"]
    Import["CsvImport / StatementImport<br/>CSV · PDFKit (HSBC)"]
    Diag["Diagnostics — on-device log"]

    UI --> State
    State --> Engine
    Engine --> State
    State --> Store
    State --> Quotes
    Quotes --> State
    Import --> State
    State --> Diag
```

- **Views** — `RootView`, `HoldingsView`, `TradesView`, `InsightsView`, `SettingsView`, `ImportView`, `StatementImportView` — render and dispatch intents only.
- **`AppState`** owns the `Ledger`, validates mutations, and triggers persistence.
- **`Engine`** is a pure, side-effect-free calculator: weighted-average cost, realized and unrealized gains, cash totals, today's P&L, daily returns and the insights snapshot.
- **`LedgerStore`** reads and writes one versioned JSON file; `Models.swift` holds the Codable model and its validation rules.
- **`MarketDataService` / `MarketDataProvider`** fetch current Tiingo IEX reference quotes, deduplicate batch requests and cache them briefly. `QuoteService` keeps the existing EOD chain and Yahoo/Nasdaq fallbacks; the calculation engine still values positions from the ledger's saved quote.
- **`CsvImport` / `HSBCStatement`** parse and validate first, and produce a reviewable `ImportReport` before anything is written.
- **`Diagnostics`** keeps raw system error text out of user-facing messages while still recording it locally.

The three non-obvious data flows:

```text
User → SwiftUI view → AppState → Ledger (validated) → LedgerStore → Documents/ledger-v2.json
                                 ↘ Engine → derived snapshot → SwiftUI view

AppState → MarketDataService → MarketDataProvider → Tiingo IEX → validated quote → Ledger → Engine
AppState → QuoteService → Tiingo EOD / Yahoo / Nasdaq → normalized history → Ledger

CSV or PDF → CsvImport / HSBCStatement → per-row validation → preview → AppState → Ledger
```

More detail, including why each decision was made, is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/CASE_STUDY.md](docs/CASE_STUDY.md).

### Project layout

```text
ios/App/App/StockLedger/   the native SwiftUI app (models, engine, store, views, importers)
ios/App/App.xcodeproj/     pure native Xcode project (zero third-party dependencies)
tests/native/              Swift test suites, compiled and run by scripts/test-native.sh
tests/fixtures/            synthetic PDF and quote API fixtures for native tests
docs/                      architecture, development, case study, user guides, screenshots
scripts/                   native tests, simulator renders, IPA build and IPA verification
releases/                  per-version release notes and manifests
```

## Tech Stack

| Layer | Technology |
| --- | --- |
| App | Swift 5, SwiftUI, UIKit lifecycle, iOS 16+ (zero third-party dependencies) |
| Storage | Local JSON in `Documents` (`ledger-v2.json`); API keys in the iOS Keychain |
| Statements | PDFKit (HSBC investment statement) and a custom CSV parser |
| Networking | `URLSession` against Tiingo, Yahoo Finance, Nasdaq, Finnhub, or a custom HTTPS endpoint |
| Tests | Native Swift suites (623 assertions), iOS Simulator 8-screen UI & calendar render checks |
| CI | GitHub Actions: `checks` on `ubuntu-latest`, native test + simulator render + unsigned IPA build on `macos-26` |
| Tooling | Xcode / `swiftc`, Python 3 (IPA & release manifest verification) |

## Testing

Native suites and simulator checks run on macOS (and automatically in CI on `macos-26`):

```sh
bash scripts/test-native.sh              # macOS — native Swift suites, 623 assertions
bash scripts/test-calendar-rendering.sh  # macOS — simulator calendar render verification
bash scripts/test-screenshots.sh         # macOS — simulator screenshot render verification
python3 releases/test_publish_release.py # cross-platform — release manifest validation
```

| Suite | What it locks down |
| --- | --- |
| Native Swift (623 assertions) | The Swift engine against golden ledgers, safety and recovery paths, diagnostics, Demo Mode, CSV/HSBC import, localization, position weights/sorting, error paths — plus a 25,000-close / 4,000-session / 1,000-trade load test |
| Simulator renders | The calendar screen and all eight README screenshots must actually render demo data; a blank or empty-state PNG fails the run |
| Release & IPA checks | Validates `Info.plist`, release manifests, and unsigned ARM64 IPA integrity via `scripts/verify-ipa.py` |

`.github/workflows/build-ios.yml` runs the native Swift suites, simulator calendar and screenshot renders, builds the unsigned IPA on `macos-26`, and verifies the IPA structure. `.github/workflows/checks.yml` runs lightweight manifest and plist checks on `ubuntu-latest`. The iOS app can only be built on macOS runners, and the artifact is **unsigned** — installing it on a device still needs your own signing identity.

> Markdown-only commits (`**/*.md`) trigger neither workflow; the same is true for pull requests that only touch Markdown.

## Getting Started

### Install on an iPhone (no coding required)

1. Download `StockLedger-unsigned.ipa` from the latest [release](https://github.com/chengxiaomingcxm/us-stock-ledger/releases).
2. Install a free signing tool such as [Sideloadly](https://sideloadly.io/) or [AltStore](https://altstore.io/) on your computer.
3. Plug in your iPhone, open the tool, drag the IPA in, and sign with your own Apple ID.
4. Keep the bundle identifier `com.personal.stockledger` and use an **update/overlay install** — do **not** uninstall the old version first, or you will lose your ledger.
5. Back up regularly from **Settings → Data → Backup & Restore → Export ledger backup**, and keep the file outside the app.

The IPA is unsigned because it is built without a paid Apple Developer account; the SHA-256 published next to each release lets you verify the file you downloaded.

### Run it from source

Requires macOS with Xcode installed (no Node.js, CocoaPods, or third-party packages required):

```sh
bash scripts/test-native.sh          # run native Swift test suites
open ios/App/App.xcodeproj           # build and run on a simulator or your own device
```

The macOS build scripts and release process are documented in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

### Market data

The app can use Tiingo for current IEX reference prices and daily history. Register for Tiingo, create an API key, then enter it under **Settings → Market data → API settings**. The app stores it in iOS Keychain and sends it only in the request authorization header. Current quote access, fields and timing depend on the account's Tiingo entitlements; quotes are not guaranteed real-time. Without a Tiingo key, existing Yahoo and Nasdaq close fallbacks remain available.

The application source license does not grant rights to redistribute Tiingo market data. Tiingo's basic and power data terms are for personal/internal use; obtain separate permission before redistributing prices in an app, website or other product.

### Releases

The current version is **1.2.0**. See the [GitHub Release](https://github.com/chengxiaomingcxm/us-stock-ledger/releases/tag/native-v1.2.0), [verified build](https://github.com/chengxiaomingcxm/us-stock-ledger/actions/runs/37905174141) and [CHANGELOG.md](CHANGELOG.md) for package details and history. Cash dividends are grouped by stock on a dedicated screen. Calendar cells show closing unrealized P&L with an amount/percentage toggle; monthly P&L sums daily investment returns including trades, not unrealized snapshots.

## Data & Privacy

### Where your data lives

- Your ledger is **one JSON file in the app's own `Documents` folder** (`ledger-v2.json`). There is no server, no account and no sync.
- Backups are files **you** export (**Settings → Data → Backup & Restore → Export ledger backup**) and keep wherever you like.
- Deleting the app deletes the ledger. Export a backup before reinstalling.

### What leaves the device

Only quote requests, and only what they need:

- **Tiingo, Yahoo Finance, Nasdaq, Finnhub or your own HTTPS endpoint** receive the **ticker symbols** you hold or ask about, so they can return prices. They never receive quantities, cost basis, cash records, prices you entered manually, or backups.
- No analytics, no crash reporting, no advertising SDK, no third-party tracking.
- Technical failures are recorded in a **local** diagnostics log on the device, so the app can show a readable message plus detail you can inspect. It is never uploaded.

### API keys

- Quote API keys are stored in the **iOS Keychain** — not in the JSON ledger — and are never included in a backup export.
- The repository contains no API key, token, secret or personal account information, in the working tree **or anywhere in its git history**. Before this work was published, the full history was scanned for private-key blocks, `API_KEY` / `SECRET` / `TOKEN` / `PASSWORD` / `PRIVATE_KEY` patterns and credential-shaped files; every match was documentation text, a test placeholder, the Keychain constant, or `${{ github.token }}`.
- If you fork this project, keep it that way: keys belong in the Keychain (or a git-ignored local file), never in a tracked one.

## Limitations

Stated plainly, so nobody has to discover them:

- **US equities and ETFs in USD only.** No multi-currency FX, so a non-USD instrument is out of scope.
- **No options, futures or short selling.** Long cash positions only.
- **No broker synchronisation.** Trades and cash records come from manual entry or statement import; there is no live brokerage API connection.
- **No automatic corporate-action processing.** Splits are recorded through the split-event model; dividends are entered manually or imported.
- **Market data depends on providers and account entitlements.** Tiingo IEX REST quotes are polled, not streamed, and may be delayed, unavailable or limited by plan. Yahoo/Nasdaq are close-price fallbacks.
- **iOS 16+ only.**
- **English and Simplified Chinese** UI strings; some edge-case strings are still English-only.

None of these are bugs — they are the current scope.

## Roadmap

**Current**

- [x] Portfolio tracking — cost basis, realized and unrealized return, cash
- [x] Transaction management
- [x] Performance analytics — today's P&L, daily-returns calendar, cumulative curve
- [x] Statement import — broker CSV, HSBC PDF
- [x] Backup and restore
- [x] Automated testing (native Swift suites, simulator render checks, IPA verification) and CI

**Recent Enhancements (v1.2+)**

- [x] Pure native Xcode project migration (zero third-party dependencies)
- [x] Portfolio mix bar, per-position weight & multi-mode holdings sorting
- [x] Collapsible trade filters & summary with focused first-run onboarding
- [x] Localized app display name (`InfoPlist.strings`) & CSV column label fix
- [x] Demo Mode, refreshed 8-screen showcase & demo video
- [x] Synced architecture, development and case-study documentation

**Future / optional**

- [ ] Additional broker import formats
- [ ] Accessibility improvements
- [ ] Localization improvements

Options trading, AI trading and broker automation are explicitly **not** on the roadmap.

## Disclaimer

> US Stock Ledger is a portfolio tracking and record-keeping tool. It does not provide investment advice, trading recommendations, or brokerage services.

Prices come from third-party providers and can be wrong, delayed or missing; always check your broker's statement for anything that matters.

## License

[MIT](LICENSE) © 2026 chengxiaomingcxm

The MIT license covers this application's source code. It does not grant rights to redistribute third-party market data; follow the relevant provider's license and account terms.

---

## Contact / Custom Development

Need a native iOS (SwiftUI) app, local-first financial tool, or custom PDF/CSV statement parser? Feel free to reach out:

- **Email**: [contact@chengxiaoming.dev](mailto:contact@chengxiaoming.dev)
- **Telegram**: [@XiaoMing_Cheng](https://t.me/XiaoMing_Cheng)
- **Portfolio**: [www.chengxiaoming.dev](https://www.chengxiaoming.dev)
