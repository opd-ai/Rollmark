import SwiftUI

struct StatsView: View {
    @ObservedObject var store: RollStore
    @ObservedObject var gear: GearStore
    @ObservedObject var settings: SettingsStore

    @State private var showingNewRoll = false

    // MARK: - Totals

    private var totalRolls: Int {
        store.rolls.count
    }

    private var totalFrames: Int {
        store.rolls.reduce(0) { $0 + $1.frames.count }
    }

    // MARK: - Frames per month

    private var monthlyFrames: [MonthlyCount] {
        let calendar = Calendar.current
        guard let currentMonth = calendar.date(
            from: calendar.dateComponents([.year, .month], from: Date())
        ) else { return [] }

        let months: [Date] = (0..<12).reversed().compactMap { offset in
            calendar.date(byAdding: .month, value: -offset, to: currentMonth)
        }

        let keys: [(year: Int, month: Int)] = months.map { date in
            let components = calendar.dateComponents([.year, .month], from: date)
            return (components.year ?? 0, components.month ?? 0)
        }

        var counts = [Int](repeating: 0, count: months.count)

        for roll in store.rolls {
            for frame in roll.frames {
                let components = calendar.dateComponents([.year, .month], from: frame.createdAt)
                if let index = keys.firstIndex(where: {
                    $0.year == components.year && $0.month == components.month
                }) {
                    counts[index] += 1
                }
            }
        }

        let symbols = calendar.shortMonthSymbols

        return months.indices.map { index in
            let month = keys[index].month
            let label = symbols.indices.contains(month - 1) ? symbols[month - 1] : ""
            return MonthlyCount(month: months[index], label: label, count: counts[index])
        }
    }

    private var framesThisYear: Int {
        monthlyFrames.reduce(0) { $0 + $1.count }
    }

    // MARK: - Breakdowns

    private var stockEntries: [BreakdownEntry] {
        var counts: [String: Int] = [:]
        for roll in store.rolls {
            let key = roll.filmStock.isEmpty ? "No film stock" : roll.filmStock
            counts[key, default: 0] += 1
        }

        return counts
            .map { key, count in
                BreakdownEntry(
                    label: key,
                    count: count,
                    share: fraction(count, of: totalRolls),
                    color: Palette.amber,
                    showsDot: false
                )
            }
            .sorted { a, b in
                if a.count != b.count { return a.count > b.count }
                return a.label.localizedCaseInsensitiveCompare(b.label) == .orderedAscending
            }
    }

    private var cameraEntries: [BreakdownEntry] {
        var counts: [String: Int] = [:]
        for roll in store.rolls {
            let key = roll.camera.isEmpty ? "No camera logged" : roll.camera
            counts[key, default: 0] += 1
        }

        return counts
            .map { key, count in
                BreakdownEntry(
                    label: key,
                    count: count,
                    share: fraction(count, of: totalRolls),
                    color: Palette.amber,
                    showsDot: false
                )
            }
            .sorted { a, b in
                if a.count != b.count { return a.count > b.count }
                return a.label.localizedCaseInsensitiveCompare(b.label) == .orderedAscending
            }
    }

    private var statusEntries: [BreakdownEntry] {
        DevelopmentStatus.allCases.compactMap { status in
            let count = store.rolls.filter { $0.status == status }.count
            guard count > 0 else { return nil }
            return BreakdownEntry(
                label: status.rawValue,
                count: count,
                share: fraction(count, of: totalRolls),
                color: status.color,
                showsDot: true
            )
        }
    }

    private func fraction(_ count: Int, of total: Int) -> Double {
        guard total > 0 else { return 0 }
        return Double(count) / Double(total)
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            if store.rolls.isEmpty {
                EmptyStatsView {
                    showingNewRoll = true
                }
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            StatTile(
                                value: totalRolls,
                                label: totalRolls == 1 ? "Roll" : "Rolls",
                                icon: "film.stack"
                            )
                            StatTile(
                                value: totalFrames,
                                label: totalFrames == 1 ? "Frame" : "Frames",
                                icon: "rectangle.on.rectangle"
                            )
                        }

                        MonthlyChartCard(
                            months: monthlyFrames,
                            framesInYear: framesThisYear
                        )

                        if !stockEntries.isEmpty {
                            BreakdownCard(
                                title: "Film stocks",
                                meta: "\(totalRolls) \(totalRolls == 1 ? "roll" : "rolls")",
                                entries: stockEntries,
                                unit: "roll"
                            )
                        }

                        if !cameraEntries.isEmpty {
                            BreakdownCard(
                                title: "Cameras",
                                meta: "\(cameraEntries.count) \(cameraEntries.count == 1 ? "body" : "bodies")",
                                entries: cameraEntries,
                                unit: "roll"
                            )
                        }

                        if !statusEntries.isEmpty {
                            BreakdownCard(
                                title: "Status",
                                meta: "\(totalRolls) \(totalRolls == 1 ? "roll" : "rolls")",
                                entries: statusEntries,
                                unit: "roll"
                            )
                        }

                        Text("Counted from the rolls and frames saved on this device.")
                            .font(.caption2)
                            .foregroundStyle(Palette.paperMuted.opacity(0.75))
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .animation(.snappy(duration: 0.3), value: totalFrames)
                }
            }
        }
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingNewRoll) {
            RollFormView(store: store, gear: gear, settings: settings)
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Data

private struct MonthlyCount: Identifiable {
    let month: Date
    let label: String
    let count: Int

    var id: Date { month }
}

private struct BreakdownEntry: Identifiable {
    let label: String
    let count: Int
    let share: Double
    let color: Color
    let showsDot: Bool

    var id: String { label }
}

// MARK: - Totals

private struct StatTile: View {
    let value: Int
    let label: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.amber)

            Text("\(value)")
                .font(.system(size: 32, weight: .semibold, design: .serif))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())

            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.inkSecondary)
                .kerning(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .modifier(PaperCard())
    }
}

// MARK: - Monthly chart

private struct MonthlyChartCard: View {
    let months: [MonthlyCount]
    let framesInYear: Int

    private let plotHeight: CGFloat = 78

    private var peak: Int {
        max(months.map(\.count).max() ?? 0, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardHeader(
                title: "Frames per month",
                meta: "\(framesInYear) in the last year"
            )

            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(months) { month in
                        column(for: month)
                    }
                }
                .frame(height: plotHeight + 18)

                Rectangle()
                    .fill(Palette.ink.opacity(0.14))
                    .frame(height: 1)
                    .padding(.bottom, 7)

                HStack(spacing: 5) {
                    ForEach(months) { month in
                        Text(month.label)
                            .font(.system(size: 8, weight: .semibold, design: .monospaced))
                            .foregroundStyle(
                                month.id == months.last?.id
                                    ? Palette.amber
                                    : Palette.inkSecondary.opacity(0.7)
                            )
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PaperCard())
    }

    private func column(for month: MonthlyCount) -> some View {
        let isCurrent = month.id == months.last?.id
        let ratio = Double(month.count) / Double(peak)
        let height = month.count == 0 ? 2 : max(CGFloat(ratio) * plotHeight, 6)

        return VStack(spacing: 5) {
            Text(month.count == 0 ? "" : "\(month.count)")
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(isCurrent ? Palette.amber : Palette.inkSecondary)
                .lineLimit(1)

            ZStack(alignment: .bottom) {
                Color.clear
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(
                        month.count == 0
                            ? Palette.ink.opacity(0.12)
                            : (isCurrent ? Palette.amber : Palette.amber.opacity(0.58))
                    )
                    .frame(height: height)
            }
            .frame(height: plotHeight)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Breakdown cards

private struct BreakdownCard: View {
    let title: String
    let meta: String
    let entries: [BreakdownEntry]
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardHeader(title: title, meta: meta)

            VStack(spacing: 12) {
                ForEach(entries) { entry in
                    BreakdownRow(entry: entry, unit: unit)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PaperCard())
    }
}

private struct BreakdownRow: View {
    let entry: BreakdownEntry
    let unit: String

    private var percentText: String {
        let value = entry.share * 100
        if value > 0 && value < 1 { return "<1%" }
        return "\(Int(value.rounded()))%"
    }

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 7) {
                if entry.showsDot {
                    Circle()
                        .fill(entry.color)
                        .frame(width: 7, height: 7)
                }

                Text(entry.label)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text("\(entry.count)")
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(Palette.ink)

                Text(entry.count == 1 ? unit : unit + "s")
                    .font(.caption2)
                    .foregroundStyle(Palette.inkSecondary)

                Text(percentText)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.inkSecondary.opacity(0.9))
                    .frame(width: 34, alignment: .trailing)
            }

            ShareBar(fraction: entry.share, color: entry.color)
        }
    }
}

private struct ShareBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.ink.opacity(0.10))

                Capsule()
                    .fill(fraction > 0 ? color : Color.clear)
                    .frame(width: max(proxy.size.width * min(max(fraction, 0), 1), 4))
            }
        }
        .frame(height: 5)
    }
}

// MARK: - Shared pieces

private struct CardHeader: View {
    let title: String
    let meta: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.inkSecondary)
                .kerning(1)

            Spacer(minLength: 8)

            Text(meta)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(Palette.inkSecondary.opacity(0.75))
                .lineLimit(1)
        }
    }
}

private struct PaperCard: ViewModifier {
    func body(content: Content) -> some View {
        content.background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.5), radius: 6, y: 3)
        )
    }
}

// MARK: - Empty state

private struct EmptyStatsView: View {
    let onStart: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Palette.amber)

            Text("Your film year starts with one roll")
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(Palette.paper)
                .multilineTextAlignment(.center)

            Text("Log a roll and its frames, and the numbers — stocks, cameras, frames per month — gather here.")
                .font(.subheadline)
                .foregroundStyle(Palette.paperMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 290)

            Button(action: onStart) {
                Text("Start a roll")
                    .font(.headline)
                    .foregroundStyle(Palette.paper)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Palette.amber))
            }
            .buttonStyle(.plain)
        }
        .padding(24)
    }
}
