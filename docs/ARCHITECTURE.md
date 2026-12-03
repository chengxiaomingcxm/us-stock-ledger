# Architecture

> Goal: a developer should understand this project in about five minutes.
> Everything below is taken from the current code; file names are the real ones.

## System Overview

A pure native SwiftUI iOS application (iOS 16+) with zero third-party dependencies.

```text
User → SwiftUI app (iOS 16+)
         ios/App/App/StockLedger/*.swift
         ├── Documents/ledger-v2.json   the ledger
         └── iOS Keychain               quote API keys
```

The project originally began as a TypeScript/Vite/Capacitor prototype before being rewritten natively in SwiftUI. In v1.2, the retired web runtime and Capacitor wrapper were completely removed, leaving a single pure Xcode project.

| Layer | Technology | Location |
| --- | --- | --- |
| UI | SwiftUI, `TabView` with four `NavigationStack`s | `RootView.swift`, `HoldingsView.swift`, `TradesView.swift`, `InsightsView.swift`, `SettingsView.swift`, `ImportView.swift`, `StatementImport.swift`, `QuoteSettingsView.swift` |
| Application | `@MainActor final class AppState` — the only write path | `Store.swift` |
| Calculation | `enum Engine` — pure functions, no I/O | `Engine.swift` |
| Presentation cache | `LedgerDerived`, precomputed and reused while its `revision` is unchanged | `Engine.swift`, `Store.swift` |
| Persistence | `enum LedgerStore` → `Documents/ledger-v2.json`, `JSONEncoder` with `.atomic` | `Store.swift` |
| Secrets | iOS Keychain (`kSecClassGenericPassword`) | `QuoteService.swift` |
| Market data | `MarketDataService` (Tiingo IEX) + `QuoteService` + `MarketClock` (US Eastern) | `MarketData.swift`, `QuoteService.swift` |
| Import | `CsvImport` (text), `HSBCStatement` + `StatementImport` (PDFKit) | `CsvImport.swift`, `HSBCStatement.swift`, `StatementImport.swift` |
| Support | `Diagnostics`, `L10n`, `DemoData`, `Models` | same folder |

Entry point: `SceneDelegate.swift` installs `UIHostingController(rootView: RootView().environmentObject(AppState()))`.

### Invariants the code deliberately enforces

These are the rules that make the numbers trustworthy, and tests exist for each of them:

1. **All money is `Decimal`, never `Double`.** Quantities, prices, fees, cash and derived totals are all `Decimal` in the Swift model.
2. **A missing quote is never zero.** Screens show "waiting for data" and summaries report `nil` rather than inventing a price.
3. **Disk first, then memory.** A save writes the file and only then updates in-memory state, so a failed write cannot leave the app believing data was stored.
4. **Imports validate the whole batch before writing anything.** The user reviews an `ImportReport` (valid / skipped / duplicate / error per row) and nothing is committed until they confirm.
5. **Deposits and withdrawals are never profit.** They move cash and cost basis, and are excluded from every P&L figure.
6. **Demo Mode is isolated.** It uses its own state and never writes into the real ledger.

## Data Flow

### Ledger write path

```mermaid
flowchart TD
    UI["SwiftUI views"]
    State["AppState<br/>@MainActor, owns Ledger"]
    Engine["Engine<br/>pure calculation"]
    Derived["LedgerDerived<br/>cached snapshot (revision keyed)"]
    Store["LedgerStore<br/>Documents/ledger-v2.json"]

    UI -->|intent| State
    State -->|validate + mutate| State
    State -->|save first| Store
    Store -->|then publish| State
    State -->|recompute| Engine
    Engine --> Derived
    Derived -->|render| UI
```

`Engine` is a pure function of `(ledger, quotes, settings)`. `LedgerDerived` is precomputed off the main thread and reused until the ledger's `revision` changes, so scrolling a large history does not recompute the portfolio.

### Market data

```text
AppState → QuoteService → Tiingo / Yahoo Finance / Nasdaq / Finnhub / custom HTTPS
                        → normalization (close, previous close, currency)
                        → cached in the ledger → Engine → UI
```

Failure handling is part of the flow, not an afterthought: a network error never clears an existing quote, and the UI distinguishes "no quote yet" from "quote is stale" by showing the quote's own date and source.

### Import

```text
CSV or PDF
   ↓  CsvImport.parse / HSBCStatement.text
raw rows
   ↓  field mapping (broker-specific → TradeField / CashField)
   ↓  per-row validation (number format, sign, required fields)
   ↓  duplicate detection against the existing ledger
ImportReport (valid / skipped / duplicate / error)
   ↓  user confirms in ImportView / StatementImportView
AppState → Ledger → LedgerStore
```

Nothing is written before confirmation, which is what makes "import twice by accident" a non-event.

## Storage Format

`Documents/ledger-v2.json` is a single JSON document holding:

- trades (symbol, side, quantity, price, fee, date, note, broker settlement amount)
- cash records (opening balance, deposit, withdrawal, dividend with tax, fee)
- quote cache (per symbol: close, previous close, date, source)
- price history and split events

The **file name carries the format generation** (`ledger-v2.json`), and the file itself also carries `format: 2` (`Ledger.currentFormat`), which `LedgerStore.decode` enforces on both the load path and the backup-restore path: a file declaring a *higher* format is refused (write protection, "update the app") instead of being decoded into a field-dropping ledger and then overwritten. Format 2 is the **1.0 data baseline**: the format has not changed since, so upgrading never clears anyone's data and ledgers/backups written from 1.0 onwards keep loading. Pre-1.0 beta ledgers and old web-app backups are **not** compatibility targets — they are neither migrated nor specially interpreted — and the app documents that plainly.

`.atomic` writes mean a crash mid-save leaves either the old file or the new one, never a half-written one.

## Error Model

Two channels, deliberately separated:

- **User-facing**: human-readable, localized messages ("This file has no recognizable trade rows.").
- **Technical**: the raw system error, kept in the on-device diagnostics log (`Diagnostics.swift`) and reachable from Settings.

`Diagnostics` never uploads anything — it is a local ring buffer meant to make a bug report possible without leaking implementation detail into the UI.

## Test Architecture

```text
tests/native/*.swift                  swiftc  — pure Swift engine: golden ledgers, safety, diagnostics,
                                                demo mode, CSV & HSBC import, market data, localization,
                                                position sorting/weights, error paths, 25k-close load test
tests/native/CalendarRenderApp.swift  simctl  — calendar render harness on iPhone simulator
tests/native/ScreenshotsApp.swift     simctl  — 8-screen render harness: real app state → PNG, asserted non-blank
releases/test_publish_release.py      Python  — release manifest & Info.plist XML validation
scripts/verify-ipa.py                 Python  — unsigned ARM64 Mach-O IPA integrity & pure-native guard
```

The native suites are compiled by `scripts/test-native.sh` from an **explicit file list**. That is intentional but sharp-edged: a Swift file that is not on that list is simply not compiled, and the suite still prints a pass. The same file must also be registered in four places in `App.xcodeproj/project.pbxproj` for the real app build. Both steps are documented in [DEVELOPMENT.md](DEVELOPMENT.md) because missing either one can produce a green-locally, red-in-CI commit.

## Deliberate Non-Goals

The architecture does not try to be a trading platform:

- no order placement, no brokerage connection;
- no multi-currency FX, no options, no short selling;
- no server, no account system, no cloud sync;
- no third-party runtime dependencies: every UI component, parser and networking layer uses Apple system frameworks.
