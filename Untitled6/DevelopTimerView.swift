import AudioToolbox
import Combine
import SwiftUI
import UIKit

// MARK: - Agitation rhythm

/// The rhythm the tank is inverted at while a roll develops.
enum AgitationRhythm: String, Codable, CaseIterable, Identifiable {
    case invert30
    case invert60
    case stand

    /// How long one invert-and-rest cycle runs; nil when the tank stands for the whole time.
    var cycle: TimeInterval? {
        switch self {
        case .invert30: return 30
        case .invert60: return 60
        case .stand: return nil
        }
    }

    /// How long the inversion itself lasts at the head of each cycle.
    static let agitationWindow: TimeInterval = 10

    var id: String { rawValue }

    var title: String {
        switch self {
        case .invert30: return "Invert every 30s"
        case .invert60: return "Invert every 60s"
        case .stand: return "Stand"
        }
    }

    var shortTitle: String {
        switch self {
        case .invert30: return "Invert 30s"
        case .invert60: return "Invert 60s"
        case .stand: return "Stand"
        }
    }

    var hint: String {
        switch self {
        case .invert30: return "10s of inversion, then 20s of rest"
        case .invert60: return "10s of inversion, then 50s of rest"
        case .stand: return "No agitation — leave the tank alone"
        }
    }

    /// Which phase the development is in after `elapsed` seconds.
    func phase(at elapsed: TimeInterval) -> DevelopPhase {
        guard let cycle else { return .stand }

        let position = max(elapsed, 0).truncatingRemainder(dividingBy: cycle)
        return position < Self.agitationWindow ? .agitate : .rest
    }

    /// How long until the next change of phase; nil for a stand development.
    func secondsUntilChange(at elapsed: TimeInterval) -> TimeInterval? {
        guard let cycle else { return nil }

        let position = max(elapsed, 0).truncatingRemainder(dividingBy: cycle)
        if position < Self.agitationWindow {
            return Self.agitationWindow - position
        }
        return cycle - position
    }

    /// The 1-based number of the invert cycle underway.
    func cycleIndex(at elapsed: TimeInterval) -> Int {
        guard let cycle else { return 1 }
        return Int(floor(max(elapsed, 0) / cycle)) + 1
    }

    /// How many invert cycles a development of `total` seconds has.
    func cycleCount(for total: TimeInterval) -> Int {
        guard let cycle else { return 1 }
        return max(Int(ceil(max(total, 0) / cycle)), 1)
    }
}

// MARK: - Phase

enum DevelopPhase: Equatable {
    case agitate
    case rest
    case stand
    case done

    var title: String {
        switch self {
        case .agitate: return "Invert now"
        case .rest: return "Rest"
        case .stand: return "Stand"
        case .done: return "Finished"
        }
    }

    var detail: String {
        switch self {
        case .agitate: return "Invert the tank gently, then set it back down."
        case .rest: return "Leave the tank alone until the next inversion."
        case .stand: return "No agitation — leave the tank alone until the timer rings."
        case .done: return "Development complete. Stop the development now."
        }
    }

    var isActive: Bool { self == .agitate }
}

// MARK: - Chime and haptic

/// The short signals a darkroom timer gives: one tick at every change, a fuller chime at the end.
private enum DevelopChime {
    static func change() {
        AudioServicesPlaySystemSound(1104)
        let generator = UIImpactFeedbackGenerator(style: .soft)
        generator.prepare()
        generator.impactOccurred()
    }

    static func finished() {
        AudioServicesPlaySystemSound(1013)
        AudioServicesPlaySystemSound(1025)
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
    }
}

// MARK: - Clock formatting

enum DevelopClock {
    /// "7:30" — rounded up, so the dial never shows zero a moment early.
    static func text(_ seconds: TimeInterval) -> String {
        let whole = Int(max(seconds, 0).rounded(.up))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    /// Reads "7:30", "07:30" or a plain number of minutes ("9") as seconds; nil when unreadable.
    static func seconds(from text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.contains(":") {
            let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  let minutes = Int(parts[0]),
                  let seconds = Int(parts[1]),
                  minutes >= 0,
                  seconds >= 0,
                  seconds < 60 else { return nil }

            let total = minutes * 60 + seconds
            return total > 0 ? total : nil
        }

        guard let minutes = Int(trimmed), minutes > 0 else { return nil }
        return min(minutes, 180) * 60
    }
}

// MARK: - Remembered settings

/// The time and rhythm last used, kept per film stock on device.
struct DevelopSettings: Codable, Equatable {
    var totalSeconds: Int
    var rhythm: AgitationRhythm
}

enum DevelopMemory {
    private static let storageKey = "rollmark.developSettings"

    static func settings(for stock: String) -> DevelopSettings? {
        all()[key(for: stock)]
    }

    static func remember(_ settings: DevelopSettings, for stock: String) {
        var stored = all()
        stored[key(for: stock)] = settings
        guard let data = try? JSONEncoder().encode(stored) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    private static func key(for stock: String) -> String {
        let trimmed = stock.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.isEmpty ? "no-stock" : trimmed
    }

    private static func all() -> [String: DevelopSettings] {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: DevelopSettings].self, from: data) else {
            return [:]
        }
        return decoded
    }
}

// MARK: - Timer model

@MainActor
final class DevelopTimerModel: ObservableObject {
    let total: TimeInterval
    let rhythm: AgitationRhythm

    @Published private(set) var remaining: TimeInterval
    @Published private(set) var isRunning = false
    @Published private(set) var isFinished = false

    private var lastTick: Date?
    private var announcedPhase: DevelopPhase = .agitate

    init(total: TimeInterval, rhythm: AgitationRhythm) {
        self.total = total
        self.rhythm = rhythm
        self.remaining = total
    }

    var elapsed: TimeInterval {
        min(max(total - remaining, 0), total)
    }

    var phase: DevelopPhase {
        isFinished ? .done : rhythm.phase(at: elapsed)
    }

    /// 1 → 0 across the countdown, for the dial.
    var ringProgress: Double {
        guard total > 0 else { return 0 }
        return min(max(remaining / total, 0), 1)
    }

    var step: Int { rhythm.cycleIndex(at: elapsed) }

    var stepCount: Int { rhythm.cycleCount(for: total) }

    var nextPhaseLine: String? {
        guard !isFinished, let next = rhythm.secondsUntilChange(at: elapsed) else { return nil }
        let upcoming: DevelopPhase = phase == .agitate ? .rest : .agitate
        return "\(upcoming.title) in \(DevelopClock.text(next))"
    }

    func start() {
        remaining = total
        isFinished = false
        isRunning = true
        lastTick = Date()
        announcedPhase = .agitate
        DevelopChime.change()
    }

    func tick() {
        guard isRunning, !isFinished else { return }

        let now = Date()
        let since = now.timeIntervalSince(lastTick ?? now)
        lastTick = now
        guard since > 0 else { return }

        remaining = max(remaining - since, 0)

        if remaining <= 0 {
            remaining = 0
            isRunning = false
            isFinished = true
            lastTick = nil
            DevelopChime.finished()
            return
        }

        let current = phase
        if current != announcedPhase {
            announcedPhase = current
            DevelopChime.change()
        }
    }

    func pause() {
        guard isRunning else { return }
        tick()
        isRunning = false
        lastTick = nil
    }

    func resume() {
        guard !isFinished else { return }
        lastTick = Date()
        isRunning = true
    }

    func restart() {
        remaining = total
        isFinished = false
        isRunning = true
        lastTick = Date()
        announcedPhase = .agitate
        DevelopChime.change()
    }
}

// MARK: - Screen

struct DevelopTimerView: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var store: RollStore
    @ObservedObject var recipes: RecipeStore

    let rollID: UUID

    @State private var totalSeconds: Int = 7 * 60 + 30
    @State private var rhythm: AgitationRhythm = .invert60
    @State private var timeField: String = "7:30"
    @State private var suggestion: String?
    @State private var model: DevelopTimerModel?
    @State private var didPrepare = false
    @State private var showingRecipes = false


    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()
    private let quickTimes = [300, 450, 570, 720, 900]

    private var roll: Roll? {
        store.rolls.first { $0.id == rollID }
    }

    /// The saved recipes kept for this roll's film stock, as one-tap shortcuts.
    private var stockRecipes: [DevelopmentRecipe] {
        recipes.stockRecipes(for: roll?.filmStock ?? "")
    }

    /// The recipe the timer is set to right now, if it still matches one.
    private var appliedRecipe: DevelopmentRecipe? {
        stockRecipes.first { $0.totalSeconds == totalSeconds && $0.rhythm == rhythm }
    }


    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        if let roll {
                            header(for: roll)
                        }

                        if let model {
                            runningSection(model)
                        } else {
                            setupSection
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Develop timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingRecipes = true
                    } label: {
                        Image(systemName: "book")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel("Recipes")
                }
            }
            .sheet(isPresented: $showingRecipes) {
                RecipesSheet(recipes: recipes)
            }
            .onAppear(perform: prepare)
            .onReceive(ticker) { _ in
                model?.tick()
            }
            .animation(.snappy(duration: 0.3), value: model == nil)
        }
        .tint(Palette.amber)
        .preferredColorScheme(.dark)
    }

    // MARK: Opening state

    private func prepare() {
        guard !didPrepare else { return }
        didPrepare = true

        guard let roll else {
            timeField = DevelopClock.text(Double(totalSeconds))
            return
        }

        let remembered = DevelopMemory.settings(for: roll.filmStock)
        if let remembered {
            rhythm = remembered.rhythm
        }

        if roll.developSeconds > 0 {
            totalSeconds = roll.developSeconds
            suggestion = "From this roll’s saved time"
        } else if let remembered {
            totalSeconds = remembered.totalSeconds
            suggestion = roll.filmStock.isEmpty
                ? "Last used development time"
                : "Last used with \(roll.filmStock)"
        } else {
            suggestion = nil
        }

        totalSeconds = min(max(totalSeconds, 10), 3 * 60 * 60)
        timeField = DevelopClock.text(Double(totalSeconds))
    }

    // MARK: Header

    private func header(for roll: Roll) -> some View {
        VStack(spacing: 5) {
            Text("ROLL \(roll.number)")
                .font(.system(.caption2, design: .monospaced).weight(.bold))
                .foregroundStyle(Palette.amber)
                .kerning(1.5)

            Text(roll.title)
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(Palette.paper)
                .multilineTextAlignment(.center)

            if let film = filmLine(for: roll) {
                Text(film)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Palette.paperMuted.opacity(0.75))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    private func filmLine(for roll: Roll) -> String? {
        var parts: [String] = []
        if !roll.filmStock.isEmpty { parts.append(roll.filmStock) }
        if !roll.iso.isEmpty { parts.append("ISO \(roll.iso)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // MARK: Setup

    private var setupSection: some View {
        VStack(spacing: 14) {
            if !stockRecipes.isEmpty {
                recipeCard
            }

            timeCard
            rhythmCard

            if let suggestion {
                HStack(spacing: 6) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.caption2.weight(.semibold))
                    Text(suggestion)
                        .font(.system(.caption, design: .monospaced))
                }
                .foregroundStyle(Palette.paperMuted.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            }

            startButton
        }
    }

    // MARK: Recipes

    private var recipeCard: some View {
        FormCard(title: "Recipes for \(roll?.filmStock ?? "")") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(stockRecipes) { recipe in
                        recipeChip(recipe)
                    }
                }
                .padding(.vertical, 1)
            }

            Text("Tap a recipe to fill in its time and agitation.")
                .font(.caption)
                .foregroundStyle(Palette.inkSecondary)
        }
    }

    private func recipeChip(_ recipe: DevelopmentRecipe) -> some View {
        let isApplied = appliedRecipe?.id == recipe.id

        return Button {
            apply(recipe)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(recipe.developerLine)
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(isApplied ? Palette.amber : Palette.ink)
                    .lineLimit(1)

                Text("\(recipe.timeText) · \(recipe.rhythm.shortTitle)")
                    .font(.caption2)
                    .foregroundStyle(isApplied ? Palette.amber.opacity(0.9) : Palette.inkSecondary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isApplied ? Palette.amber.opacity(0.14) : Palette.ink.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isApplied ? Palette.amber.opacity(0.5) : Palette.ink.opacity(0.1), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Recipe \(recipe.developerLine), \(recipe.timeText), \(recipe.rhythm.title)")
        .accessibilityHint("Fills in the time and agitation")
    }

    private func apply(_ recipe: DevelopmentRecipe) {
        withAnimation(.snappy(duration: 0.2)) {
            totalSeconds = recipe.totalSeconds
            timeField = DevelopClock.text(Double(recipe.totalSeconds))
            rhythm = recipe.rhythm
            suggestion = "From the \(recipe.developerLine) recipe"
        }
    }

    private var timeCard: some View {
        FormCard(title: "Total time") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("7:30", text: $timeField)
                    .font(.system(.title2, design: .monospaced).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .tint(Palette.amber)
                    .keyboardType(.numbersAndPunctuation)
                    .onChange(of: timeField) { _, value in
                        if let parsed = DevelopClock.seconds(from: value) {
                            totalSeconds = parsed
                        }
                    }

                Text("min:sec")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Palette.inkSecondary)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Palette.paperMuted))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickTimes, id: \.self) { seconds in
                        Button {
                            applyQuickTime(seconds)
                        } label: {
                            Text(DevelopClock.text(Double(seconds)))
                                .font(.system(.caption, design: .monospaced).weight(.medium))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(totalSeconds == seconds ? Palette.amber.opacity(0.2) : Palette.ink.opacity(0.06))
                                )
                                .overlay(
                                    Capsule().strokeBorder(totalSeconds == seconds ? Palette.amber.opacity(0.6) : .clear, lineWidth: 1)
                                )
                                .foregroundStyle(totalSeconds == seconds ? Palette.amber : Palette.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private var rhythmCard: some View {
        FormCard(title: "Agitation") {
            VStack(spacing: 8) {
                ForEach(AgitationRhythm.allCases) { option in
                    rhythmRow(option)
                }
            }
        }
    }

    private func rhythmRow(_ option: AgitationRhythm) -> some View {
        let isOn = rhythm == option

        return Button {
            withAnimation(.snappy(duration: 0.2)) { rhythm = option }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isOn ? Palette.amber : Palette.inkSecondary.opacity(0.5))

                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isOn ? Palette.ink : Palette.inkSecondary)

                    Text(option.hint)
                        .font(.caption2)
                        .foregroundStyle(Palette.inkSecondary.opacity(0.9))
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isOn ? Palette.amber.opacity(0.12) : Palette.ink.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isOn ? Palette.amber.opacity(0.45) : .clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var startButton: some View {
        Button(action: start) {
            VStack(spacing: 3) {
                Text("Start development")
                    .font(.headline)
                Text("\(DevelopClock.text(Double(totalSeconds))) · \(rhythm.title.lowercased())")
                    .font(.system(.caption, design: .monospaced))
                    .opacity(0.85)
            }
            .foregroundStyle(Palette.paper)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.amber))
            .shadow(color: Palette.shadow.opacity(0.5), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }

    private func applyQuickTime(_ seconds: Int) {
        withAnimation(.snappy(duration: 0.2)) {
            totalSeconds = seconds
            timeField = DevelopClock.text(Double(seconds))
        }
    }

    private func start() {
        let seconds = min(max(totalSeconds, 10), 3 * 60 * 60)
        totalSeconds = seconds
        timeField = DevelopClock.text(Double(seconds))

        if let roll {
            var updated = roll
            updated.developSeconds = seconds
            store.update(updated)
        }

        DevelopMemory.remember(
            DevelopSettings(totalSeconds: seconds, rhythm: rhythm),
            for: roll?.filmStock ?? ""
        )

        let session = DevelopTimerModel(total: TimeInterval(seconds), rhythm: rhythm)
        session.start()

        withAnimation(.snappy(duration: 0.3)) {
            model = session
        }
    }

    // MARK: Running

    private func runningSection(_ model: DevelopTimerModel) -> some View {
        VStack(spacing: 16) {
            timerDial(model)

            Text("\(DevelopClock.text(model.total)) total · \(model.rhythm.title.lowercased())")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(Palette.paperMuted.opacity(0.7))

            phaseCard(model)
            controls(model)
        }
    }

    private func timerDial(_ model: DevelopTimerModel) -> some View {
        ZStack {
            Circle()
                .stroke(Palette.paper.opacity(0.10), lineWidth: 12)

            Circle()
                .trim(from: 0, to: model.ringProgress)
                .stroke(
                    model.phase.isActive ? Palette.amber : Palette.paperMuted.opacity(0.9),
                    style: StrokeStyle(lineWidth: 12, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.3), value: model.ringProgress)

            VStack(spacing: 8) {
                Text(DevelopClock.text(model.remaining))
                    .font(.system(size: 56, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.paper)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)

                Text(statusLabel(model))
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(model.phase.isActive ? Palette.amber : Palette.paperMuted.opacity(0.75))
                    .kerning(1.5)
            }
            .padding(.horizontal, 26)
        }
        .frame(width: 250, height: 250)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(DevelopClock.text(model.remaining)) remaining, \(statusLabel(model).lowercased())")
    }

    private func statusLabel(_ model: DevelopTimerModel) -> String {
        if model.isFinished { return "DEVELOPED" }
        if !model.isRunning { return "PAUSED" }
        return "REMAINING"
    }

    private func phaseCard(_ model: DevelopTimerModel) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Circle()
                    .fill(model.phase.isActive ? Palette.amber : Palette.inkSecondary.opacity(0.4))
                    .frame(width: 8, height: 8)

                Text(model.phase.title.uppercased())
                    .font(.system(.footnote, design: .monospaced).weight(.bold))
                    .kerning(1.2)
                    .foregroundStyle(model.phase.isActive ? Palette.amber : Palette.ink)

                Spacer(minLength: 0)

                if !model.isFinished, model.rhythm.cycle != nil {
                    Text("STEP \(model.step) / \(model.stepCount)")
                        .font(.system(.caption2, design: .monospaced).weight(.semibold))
                        .foregroundStyle(Palette.inkSecondary)
                }
            }

            Text(model.phase.detail)
                .font(.callout)
                .foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let next = model.nextPhaseLine, model.isRunning {
                Text(next)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Palette.inkSecondary.opacity(0.8))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.5), radius: 6, y: 3)
        )
    }

    private func controls(_ model: DevelopTimerModel) -> some View {
        VStack(spacing: 10) {
            if model.isFinished {
                Button {
                    withAnimation(.snappy(duration: 0.3)) { model.restart() }
                } label: {
                    Label("Start again", systemImage: "arrow.counterclockwise")
                        .font(.headline)
                        .foregroundStyle(Palette.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.amber))
                }
                .buttonStyle(.plain)

                Button("Done") { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.paperMuted)
                    .padding(.vertical, 6)
            } else {
                Button {
                    if model.isRunning {
                        model.pause()
                    } else {
                        model.resume()
                    }
                } label: {
                    Label(model.isRunning ? "Pause" : "Resume", systemImage: model.isRunning ? "pause.fill" : "play.fill")
                        .font(.headline)
                        .foregroundStyle(Palette.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.amber))
                }
                .buttonStyle(.plain)

                Button {
                    model.restart()
                } label: {
                    Label("Restart", systemImage: "arrow.counterclockwise")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Palette.paper.opacity(0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(Palette.paperMuted.opacity(0.35), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}
