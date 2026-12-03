import SwiftUI

struct HoldingsView: View {
    @EnvironmentObject private var state: AppState
    let onAdd: () -> Void
    var onOpenSettings: () -> Void = {}

    @State private var detailSymbol: String?
    @State private var quoteSymbol: String?
    @AppStorage("backup.lastExport") private var lastExport = 0.0
    @AppStorage("appearance.colors") private var colorSchemePreference = "green-up"
    @AppStorage("holdings.sort") private var sortRaw = Engine.PositionSort.valueDesc.rawValue
    @Environment(\.colorScheme) private var colorScheme

    private var summary: LedgerSummary { state.summary }
    private var sortOrder: Engine.PositionSort {
        Engine.PositionSort(rawValue: sortRaw) ?? .valueDesc
    }
    private var sortedOpenPositions: [Position] {
        Engine.sortedPositions(summary.open, by: sortOrder)
    }
    private var allocationSlices: [Engine.AllocationSlice] {
        Engine.allocationSlices(summary)
    }

    var body: some View {
        List {
            if state.ledger.trades.isEmpty && !state.demo {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 10) {
                            Image(systemName: "wallet.bifold")
                                .font(.title2)
                                .foregroundStyle(Color.accentColor)
                            Text(L10n.tr("欢迎使用持仓账本"))
                                .font(.title3.weight(.semibold))
                        }
                        Text(L10n.tr("本机记录美股买卖、成本与每日收益，无需账号，数据仅保存在你的设备上。"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        VStack(spacing: 10) {
                            Button(action: onAdd) {
                                Text(L10n.tr("记录第一笔交易"))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            Button { state.enterDemo() } label: {
                                Text(L10n.tr("试用示例账本"))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            Button(L10n.tr("导入券商 CSV 或结单"), action: onOpenSettings)
                                .font(.footnote)
                                .padding(.top, 2)
                        }
                    }
                    .padding(.vertical, 8)
                }
            } else {
                if !state.ledger.trades.isEmpty, !state.demo, BackupReminder.overdue(lastExport) {
                    Section {
                        HStack(spacing: 10) {
                            Label(L10n.tr(lastExport > 0 ? "距上次备份已超过 30 天" : "还没有导出过账本备份"), systemImage: "clock.badge.exclamationmark")
                                .font(.footnote)
                            Spacer()
                            Button(L10n.tr("去备份"), action: onOpenSettings).font(.footnote)
                        }
                    }
                }
                Section {
                    TodayCard()
                }
                Section(L10n.tr("持有收益")) {
                    // V1.0 最后一轮 UI：金额与收益率合并成一行，计算口径未变。
                    // 百分比只在分母站得住时才给：这里分母是持仓成本（不会被入金/出金扰动）。
                    // 已实现收益没有可比的持仓基数，所以不给百分比（见审计书 P1-2）。
                    ProfitRow(label: L10n.tr("浮动收益"), value: summary.unrealized,
                              detail: summary.cost > 0 ? Fmt.percent(summary.unrealized.map { $0 / summary.cost }) : nil)
                    LabeledContent(L10n.tr("持仓成本"), value: Fmt.money(summary.cost))
                    ProfitRow(label: L10n.tr("已实现收益"), value: summary.realized)
                    ProfitRow(label: L10n.tr("累计投资收益"), value: summary.totalProfit)
                    if !summary.missing.isEmpty {
                        Label("\(summary.missing.count) \(L10n.tr("只持仓待报价"))", systemImage: "questionmark.circle")
                            .foregroundStyle(.secondary)
                    }
                }
                if !allocationSlices.isEmpty {
                    Section(L10n.tr("持仓分布")) {
                        PortfolioAllocationCard(slices: allocationSlices)
                    }
                }
                Section {
                    if summary.open.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(L10n.tr("从第一笔投资开始")).font(.headline)
                            Text(L10n.tr("当前没有持仓。"))
                                .font(.footnote).foregroundStyle(.secondary)
                            Button(L10n.tr("记录第一笔交易"), action: onAdd)
                        }
                        .padding(.vertical, 6)
                    } else {
                        ForEach(sortedOpenPositions) { position in
                            Button { detailSymbol = position.symbol } label: { row(position) }
                                .buttonStyle(.plain)
                        }
                    }
                } header: {
                    HStack {
                        Text(L10n.tr("我的持仓"))
                        Spacer()
                        if summary.open.count > 1 {
                            Menu {
                                Picker(L10n.tr("排序方式"), selection: $sortRaw) {
                                    ForEach(Engine.PositionSort.allCases) { option in
                                        Text(option.label).tag(option.rawValue)
                                    }
                                }
                            } label: {
                                Label(sortOrder.label, systemImage: "arrow.up.arrow.down")
                                    .font(.caption)
                                    .textCase(nil)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(L10n.tr("持仓账本"))
        // 示例模式只读，不摆一个按下去只会报错的入口。
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if !state.demo {
                    Button(action: onAdd) { Image(systemName: "plus") }
                        .accessibilityLabel(L10n.tr("记一笔"))
                }
            }
        }
        .sheet(item: Binding(get: { detailSymbol.map(SymbolBox.init) }, set: { detailSymbol = $0?.value })) { box in
            PositionDetailView(symbol: box.value, onEditQuote: { quoteSymbol = box.value })
                .environmentObject(state)
        }
        .sheet(item: Binding(get: { quoteSymbol.map(SymbolBox.init) }, set: { quoteSymbol = $0?.value })) { box in
            QuoteFormView(symbol: box.value)
                .environmentObject(state)
        }
    }

    private func row(_ position: Position) -> some View {
        let daily = state.displayReturn.rows.first { $0.symbol == position.symbol }
        let weight = Engine.positionWeight(position, in: summary)
        let weightSuffix = weight.map { " · \(Fmt.sharePercent($0))" } ?? ""
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(position.symbol).font(.headline)
                    Text("\(Fmt.quantity(position.quantity)) \(L10n.tr("股")) · \(L10n.tr("市值")) \(Fmt.money(position.value))\(weightSuffix)")
                        .font(.caption).foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                Text("\(L10n.tr("行情")) \(position.quote?.date ?? L10n.tr("待报价"))")
                    .font(.caption2).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
            }
            labeledReturn("持仓收益", amount: position.unrealized,
                          percent: position.unrealized.map { $0 / max(position.cost, 1) })
            labeledReturn("今日涨跌", amount: daily?.pnl, percent: daily?.percent)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.tr("{}，{} 股，持仓收益 {}，今日涨跌 {}", position.symbol, Fmt.quantity(position.quantity), Fmt.signedMoney(position.unrealized), Fmt.signedMoney(daily?.pnl)))
    }

    private func labeledReturn(_ label: String, amount: Decimal?, percent: Decimal?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Text(L10n.tr(label)).font(.caption).foregroundStyle(.secondary).fixedSize()
                Spacer(minLength: 12)
                returnValues(amount: amount, percent: percent)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.tr(label)).font(.caption).foregroundStyle(.secondary)
                returnValues(amount: amount, percent: percent)
            }
        }
    }

    private func returnValues(amount: Decimal?, percent: Decimal?) -> some View {
        HStack(spacing: 16) {
            Text(percent.map { Fmt.percent($0) } ?? "—")
                .font(.caption).monospacedDigit().foregroundStyle(pnlColor(amount))
            AmountText(value: amount).font(.caption.weight(.semibold))
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func pnlColor(_ value: Decimal?) -> Color {
        guard let value else { return .secondary }
        let colors = ThemeColors(redUp: colorSchemePreference == "red-up")
        if value > 0 { return colors.gain(colorScheme) }
        if value < 0 { return colors.loss(colorScheme) }
        return .primary
    }

}

struct PortfolioAllocationCard: View {
    let slices: [Engine.AllocationSlice]

    private static let palette: [Color] = [
        .blue, .teal, .indigo, .orange, .purple
    ]

    private func color(for index: Int, isOther: Bool) -> Color {
        if isOther { return .secondary.opacity(0.45) }
        return Self.palette[index % Self.palette.count]
    }

    private func title(for slice: Engine.AllocationSlice) -> String {
        slice.isOther ? L10n.tr("其他") : slice.symbol
    }

    private var accessibilitySummary: String {
        slices.map { "\(title(for: $0)) \(Fmt.sharePercent($0.weight))" }.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { geo in
                let gap: CGFloat = 2
                let usableWidth = max(0, geo.size.width - CGFloat(max(slices.count - 1, 0)) * gap)
                HStack(spacing: gap) {
                    ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                        let weight = max(0, NSDecimalNumber(decimal: slice.weight).doubleValue)
                        Rectangle()
                            .fill(color(for: index, isOther: slice.isOther))
                            .frame(width: max(2, usableWidth * CGFloat(weight)))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipShape(Capsule())
            }
            .frame(height: 10)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(color(for: index, isOther: slice.isOther))
                            .frame(width: 8, height: 8)
                        Text(title(for: slice))
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Text(Fmt.sharePercent(slice.weight))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.tr("持仓分布，{}", accessibilitySummary))
    }
}

struct SymbolBox: Identifiable {
    let value: String
    var id: String { value }
}

struct TodayCard: View {
    @State private var selectedDay: Engine.DayReturn?
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @AppStorage("appearance.colors") private var colorPreference = "green-up"

    var body: some View {
        let result = state.displayReturn
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.tr(result.title)).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Button {
                    Task { await state.refreshMarketData() }
                } label: {
                    if state.syncingQuotes || state.syncingHistory {
                        ProgressView().controlSize(.small)
                    } else {
                        Label(L10n.tr("同步行情"), systemImage: "arrow.clockwise")
                    }
                }
                .font(.footnote)
                .disabled(state.syncingQuotes || state.syncingHistory || state.ledger.trades.isEmpty || state.demo)
            }
            Text(result.pnl == nil ? L10n.tr("待补全") : Fmt.signedMoney(result.pnl))
                .font(.largeTitle.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(profitColor(result.pnl))
            Text(L10n.tr(result.caption)).font(.footnote).foregroundStyle(.secondary)
            if let percent = result.percent {
                Text("\(L10n.tr("较上一收盘")) \(Fmt.percent(percent))")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            LabeledContent(L10n.tr("持仓市值"), value: Fmt.money(state.summary.value))
                .font(.footnote)
            if let day = state.dayReturns.first(where: { $0.date == result.date }) {
                Button(L10n.tr("收益明细")) { selectedDay = day }.font(.footnote)
            }
            ForEach(result.rows.filter { $0.reason != nil }) { row in
                Label(L10n.tr("{}：{}", row.symbol, L10n.tr(row.reason ?? "")), systemImage: "exclamationmark.triangle")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            ForEach(state.quoteErrors.sorted { $0.key < $1.key }, id: \.key) { entry in
                Label("\(entry.key) " + L10n.tr("刷新失败") + ": \(entry.value)", systemImage: "wifi.exclamationmark")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .sheet(item: $selectedDay) { day in
            DayReturnDetail(row: day).environmentObject(state)
        }
    }

    /// 今日盈亏同样跟随涨跌配色设置，不用系统默认颜色。
    private func profitColor(_ value: Decimal?) -> Color {
        guard let value else { return .secondary }
        let colors = ThemeColors(redUp: colorPreference == "red-up")
        if value > 0 { return colors.gain(scheme) }
        if value < 0 { return colors.loss(scheme) }
        return .primary
    }
}

struct PositionDetailView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let symbol: String
    var onEditQuote: () -> Void = {}

    var body: some View {
        NavigationStack {
            List {
                if let position = state.summary.open.first(where: { $0.symbol == symbol }) {
                    Section {
                        ProfitRow(label: L10n.tr("浮动收益"), value: position.unrealized)
                        LabeledContent(L10n.tr("持有股数"), value: Fmt.quantity(position.quantity))
                        LabeledContent(L10n.tr("持仓市值"), value: Fmt.money(position.value))
                        LabeledContent(L10n.tr("仓位占比"), value: Fmt.sharePercent(Engine.positionWeight(position, in: state.summary)))
                        LabeledContent(L10n.tr("平均成本"), value: Fmt.money(position.average))
                        LabeledContent(L10n.tr("持仓成本"), value: Fmt.money(position.cost))
                    }
                    Section(L10n.tr("参考股价")) {
                        LabeledContent(L10n.tr("报价"), value: position.quote.map { Fmt.money($0.price) } ?? L10n.tr("待报价"))
                        LabeledContent(L10n.tr("报价日期"), value: position.quote?.date ?? "—")
                        LabeledContent(L10n.tr("报价来源"), value: position.quote?.sourceLabel ?? "—")
                        if let quote = position.quote, Engine.isStaleQuote(quote) {
                            // 不能把日期插进 key：`L10n.tr` 查的是静态表，插值后的 key 永远查不到，
                            // 英文界面会原样显示中文。按 L10n 里已有的两段拼接。
                            Label(L10n.tr("报价较早（") + quote.date + L10n.tr("），可用下方按钮同步最新行情。"), systemImage: "clock")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        if let previous = state.previousClose[position.symbol] {
                            LabeledContent(L10n.tr("上一收盘"), value: "\(Fmt.money(previous))\(state.previousCloseDates[position.symbol].map { "（\($0)）" } ?? "")")
                        }
                        Button(L10n.tr("更新股价"), action: onEditQuote)
                        Button(L10n.tr("同步行情")) { Task { await state.refreshMarketData() } }
                            .disabled(state.syncingQuotes || state.syncingHistory || state.demo)
                    }
                    Section(L10n.tr("相关交易")) {
                        let related = Array(Ledger.sortedTrades(state.ledger.trades.filter { $0.symbol == symbol }).reversed())
                        if related.isEmpty {
                            Text(L10n.tr("暂无该股票的交易记录。")).foregroundStyle(.secondary)
                        } else {
                            ForEach(related) { trade in
                                LabeledContent("\(trade.date) · \(trade.side.label) \(Fmt.quantity(trade.quantity)) \(L10n.tr("股"))",
                                               value: Fmt.money(trade.gross))
                            }
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.tr("已无持仓")).font(.headline)
                        Text(L10n.tr("该股票已全部卖出。")).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(symbol)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L10n.tr("完成")) { dismiss() } } }
        }
    }
}

struct QuoteFormView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let symbol: String

    @State private var price = ""
    @State private var date = Fmt.today
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L10n.tr("股价（美元）"), text: $price).keyboardType(.decimalPad)
                    DatePicker(L10n.tr("报价日期（美东）"), selection: Binding(
                        get: { DateFormatter.ledgerDate.date(from: date) ?? Date() },
                        set: { date = DateFormatter.ledgerDate.string(from: $0) }
                    ), in: ...Date(), displayedComponents: .date)
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("\(L10n.tr("更新")) \(symbol) \(L10n.tr("股价"))")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L10n.tr("取消")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(L10n.tr("保存")) { save() } }
            }
        }
    }

    private func save() {
        guard let value = Decimal(string: price.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US")), value > 0 else {
            error = L10n.tr("请填写大于 0 的股价。")
            return
        }
        state.setQuote(symbol: symbol, price: value, date: date)
        dismiss()
    }
}

extension DateFormatter {
    static let ledgerDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
