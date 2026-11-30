import SwiftUI

struct RollsView: View {
    @StateObject private var store = RollStore()
    @StateObject private var gear = GearStore()
    @StateObject private var recipes = RecipeStore()
    @StateObject private var settings = SettingsStore()
    @State private var showingNewRoll = false
    @State private var rollPendingDeletion: Roll?

    @State private var query = ""
    @State private var statusFilters: Set<DevelopmentStatus> = []
    @State private var cameraFilter: String?

    @State private var showingStats = false
    @State private var showingGear = false
    @State private var showingImport = false
    @State private var showingSettings = false

    @State private var exportedFile: ExportedFile?
    @State private var exportFailed = false
    /// The short "Roll 7 added" confirmation after a duplicate, cleared on its own.
    @State private var duplicateConfirmation: RollConfirmation?

    // MARK: - Derived data

    private var sortedRolls: [Roll] {
        store.rolls.sorted { a, b in
            if a.progressOrder != b.progressOrder {
                return a.progressOrder < b.progressOrder
            }
            return a.createdAt > b.createdAt
        }
    }

    private var cameras: [String] {
        Set(store.rolls.map(\.camera).filter { !$0.isEmpty })
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var filteredRolls: [Roll] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)

        return sortedRolls.filter { roll in
            if !statusFilters.isEmpty && !statusFilters.contains(roll.status) {
                return false
            }
            if let camera = cameraFilter, roll.camera != camera {
                return false
            }
            if !text.isEmpty && !roll.matches(text) {
                return false
            }
            return true
        }
    }

    private var hasActiveFilters: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !statusFilters.isEmpty
            || cameraFilter != nil
    }

    private var totalFrames: Int {
        store.rolls.reduce(0) { $0 + $1.frames.count }
    }

    private var stockCounts: [StockCount] {
        var counts: [String: Int] = [:]
        for roll in store.rolls {
            let key = roll.filmStock.isEmpty ? "No film stock" : roll.filmStock
            counts[key, default: 0] += 1
        }
        return counts
            .map { StockCount(stock: $0.key, count: $0.value) }
            .sorted { a, b in
                if a.count != b.count { return a.count > b.count }
                return a.stock.localizedCaseInsensitiveCompare(b.stock) == .orderedAscending
            }
    }

    private func clearFilters() {
        withAnimation(.snappy(duration: 0.25)) {
            query = ""
            statusFilters = []
            cameraFilter = nil
        }
    }

    private func exportLibrary() {
        guard let url = RollCSV.libraryFile(rolls: store.rolls) else {
            exportFailed = true
            return
        }
        exportedFile = ExportedFile(url: url)
    }

    /// Adds a copy of the roll to the library and names its number, so the copy is easy to find.
    private func duplicate(_ roll: Roll) {
        let copy = store.duplicate(roll)
        let confirmation = RollConfirmation(number: copy.number)

        withAnimation(.snappy(duration: 0.3)) {
            duplicateConfirmation = confirmation
        }

        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard duplicateConfirmation?.id == confirmation.id else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                duplicateConfirmation = nil
            }
        }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()

                if store.rolls.isEmpty {
                    EmptyLibraryView {
                        showingNewRoll = true
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            SummaryStrip(
                                totalRolls: store.rolls.count,
                                totalFrames: totalFrames,
                                stockCounts: stockCounts
                            )

                            SearchField(text: $query)

                            FilterBar(
                                statusFilters: $statusFilters,
                                cameraFilter: $cameraFilter,
                                cameras: cameras,
                                hasActiveFilters: hasActiveFilters,
                                onClear: clearFilters
                            )

                            if filteredRolls.isEmpty {
                                NoResultsView(query: query, onClear: clearFilters)
                            } else {
                                ForEach(filteredRolls) { roll in
                                    NavigationLink(value: roll.id) {
                                        RollCard(roll: roll)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button {
                                            duplicate(roll)
                                        } label: {
                                            Label("Duplicate roll", systemImage: "doc.on.doc")
                                        }

                                        Button(role: .destructive) {
                                            rollPendingDeletion = roll
                                        } label: {
                                            Label("Delete roll", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .animation(.snappy(duration: 0.3), value: filteredRolls)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .overlay(alignment: .bottom) {
                if let duplicateConfirmation {
                    CaptureConfirmationPill(text: duplicateConfirmation.text)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .animation(.snappy(duration: 0.3), value: duplicateConfirmation)
            .navigationTitle("Rolls")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel("Settings")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingStats = true
                    } label: {
                        Image(systemName: "chart.bar.xaxis")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel("Statistics")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingGear = true
                    } label: {
                        Image(systemName: "camera")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel("Gear presets")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showingImport = true
                        } label: {
                            Label("Import rolls", systemImage: "square.and.arrow.down")
                        }

                        Button {
                            exportLibrary()
                        } label: {
                            Label("Export library as CSV", systemImage: "square.and.arrow.up")
                        }
                        .disabled(store.rolls.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel("Import and export")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewRoll = true
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                }
            }
            .sheet(isPresented: $showingNewRoll) {
                RollFormView(store: store, gear: gear, settings: settings)
            }
            .sheet(item: $exportedFile) { file in
                ShareSheet(items: [file.url])
            }
            .alert("Couldn’t create the CSV", isPresented: $exportFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Rollmark couldn’t write the export file. Try again.")
            }
            .navigationDestination(for: UUID.self) { rollID in
                RollDetailView(store: store, gear: gear, settings: settings, recipes: recipes, rollID: rollID)
            }
            .navigationDestination(isPresented: $showingStats) {
                StatsView(store: store, gear: gear, settings: settings)
            }
            .navigationDestination(isPresented: $showingGear) {
                GearView(gear: gear)
            }
            .navigationDestination(isPresented: $showingImport) {
                ImportView(store: store)
            }
            .navigationDestination(isPresented: $showingSettings) {
                SettingsView(settings: settings, gear: gear)
            }
            .confirmationDialog(
                "Delete this roll?",
                isPresented: Binding(
                    get: { rollPendingDeletion != nil },
                    set: { if !$0 { rollPendingDeletion = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete roll", role: .destructive) {
                    if let roll = rollPendingDeletion {
                        RollReminders.cancel(for: roll.id)
                        store.delete(roll)
                    }
                    rollPendingDeletion = nil
                }
                Button("Cancel", role: .cancel) {
                    rollPendingDeletion = nil
                }
            } message: {
                Text("The roll and all of its frame notes will be removed.")
            }
        }
        .tint(Palette.amber)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Summary strip

private struct SummaryStrip: View {
    let totalRolls: Int
    let totalFrames: Int
    let stockCounts: [StockCount]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 0) {
                summaryStat(value: totalRolls, label: totalRolls == 1 ? "Roll" : "Rolls")

                Rectangle()
                    .fill(Palette.ink.opacity(0.12))
                    .frame(width: 1, height: 30)
                    .padding(.horizontal, 16)

                summaryStat(value: totalFrames, label: totalFrames == 1 ? "Frame shot" : "Frames shot")

                Spacer(minLength: 0)
            }

            Rectangle()
                .fill(Palette.ink.opacity(0.12))
                .frame(height: 1)

            if !stockCounts.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(stockCounts) { entry in
                            HStack(spacing: 5) {
                                Text(entry.stock)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(Palette.inkSecondary)
                                Text("×\(entry.count)")
                                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                                    .foregroundStyle(Palette.amber)
                            }
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Palette.amber.opacity(0.12)))
                            .overlay(Capsule().strokeBorder(Palette.amber.opacity(0.35), lineWidth: 1))
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.5), radius: 6, y: 3)
        )
    }

    private func summaryStat(value: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.inkSecondary)
                .kerning(1)
        }
    }
}

private struct StockCount: Identifiable {
    let stock: String
    let count: Int

    var id: String { stock }
}

// MARK: - Search field

private struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.inkSecondary)

            TextField(
                "Search",
                text: $text,
                prompt: Text("Search rolls, cameras, film, notes")
                    .foregroundColor(Palette.inkSecondary)
            )
            .font(.subheadline)
            .foregroundStyle(Palette.ink)
            .tint(Palette.amber)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .submitLabel(.search)

            if !text.isEmpty {
                Button {
                    withAnimation(.snappy(duration: 0.2)) { text = "" }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Palette.inkSecondary.opacity(0.7))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.4), radius: 4, y: 2)
        )
    }
}

// MARK: - Status chips and camera filter

private struct FilterBar: View {
    @Binding var statusFilters: Set<DevelopmentStatus>
    @Binding var cameraFilter: String?
    let cameras: [String]
    let hasActiveFilters: Bool
    let onClear: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(DevelopmentStatus.allCases) { status in
                            StatusFilterChip(
                                status: status,
                                isOn: statusFilters.contains(status)
                            ) {
                                withAnimation(.snappy(duration: 0.2)) { toggle(status) }
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }

                cameraMenu
            }

            if hasActiveFilters {
                Button(action: onClear) {
                    Text("Clear filters")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.amber.opacity(0.85))
                        .kerning(1)
                        .textCase(.uppercase)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var cameraMenu: some View {
        Menu {
            Button {
                cameraFilter = nil
            } label: {
                if cameraFilter == nil {
                    Label("All cameras", systemImage: "checkmark")
                } else {
                    Text("All cameras")
                }
            }

            if !cameras.isEmpty {
                Divider()
                ForEach(cameras, id: \.self) { camera in
                    Button {
                        cameraFilter = camera
                    } label: {
                        if cameraFilter == camera {
                            Label(camera, systemImage: "checkmark")
                        } else {
                            Text(camera)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "camera")
                    .font(.system(size: 11, weight: .semibold))
                Text(cameraFilter ?? "Camera")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .frame(maxWidth: 110, alignment: .leading)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                Capsule().fill(cameraFilter == nil ? Palette.paper.opacity(0.07) : Palette.amber.opacity(0.18))
            )
            .overlay(
                Capsule().strokeBorder(cameraFilter == nil ? Palette.paper.opacity(0.18) : Palette.amber.opacity(0.6), lineWidth: 1)
            )
            .foregroundStyle(cameraFilter == nil ? Palette.paperMuted : Palette.amber)
        }
    }

    private func toggle(_ status: DevelopmentStatus) {
        if statusFilters.contains(status) {
            statusFilters.remove(status)
        } else {
            statusFilters.insert(status)
        }
    }
}

private struct StatusFilterChip: View {
    let status: DevelopmentStatus
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(status.rawValue)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(isOn ? status.color.opacity(0.22) : Palette.paper.opacity(0.07))
                )
                .overlay(
                    Capsule().strokeBorder(isOn ? status.color.opacity(0.65) : Palette.paper.opacity(0.18), lineWidth: 1)
                )
                .foregroundStyle(isOn ? status.color : Palette.paperMuted)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - No results

private struct NoResultsView: View {
    let query: String
    let onClear: () -> Void

    private var message: String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "No rolls match these filters. Try clearing them."
        }
        return "No rolls match “\(trimmed)”. Try another search or clear the filters."
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Palette.amber)

            Text("No matching rolls")
                .font(.system(.headline, design: .serif))
                .foregroundStyle(Palette.paper)

            Text(message)
                .font(.caption)
                .foregroundStyle(Palette.paperMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 270)

            Button(action: onClear) {
                Text("Clear search and filters")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.amber)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .overlay(Capsule().strokeBorder(Palette.amber.opacity(0.5), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}

// MARK: - Roll card

private struct RollCard: View {
    let roll: Roll

    private var equipmentLine: String {
        [roll.camera, roll.lens].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var filmLine: String {
        var parts: [String] = []
        if !roll.filmStock.isEmpty { parts.append(roll.filmStock) }
        if !roll.iso.isEmpty { parts.append("ISO \(roll.iso)") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("ROLL \(roll.number)")
                        .font(.system(.caption, design: .monospaced).weight(.bold))
                        .foregroundStyle(Palette.amber)
                        .kerning(1)

                    Text(roll.title)
                        .font(.system(.title3, design: .serif).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)

                    if !equipmentLine.isEmpty {
                        Label(equipmentLine, systemImage: "camera")
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkSecondary)
                            .lineLimit(1)
                    }

                    if !filmLine.isEmpty {
                        Label(filmLine, systemImage: "film")
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                StatusChip(status: roll.status)
            }

            RollProgress(roll: roll)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.5), radius: 6, y: 3)
        )
    }
}

// MARK: - Empty state

private struct EmptyLibraryView: View {
    let onStart: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "film.stack")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Palette.amber)

            Text("No rolls yet")
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(Palette.paper)

            Text("Start your first roll and capture what you shoot before the negatives come back.")
                .font(.subheadline)
                .foregroundStyle(Palette.paperMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 280)

            Button(action: onStart) {
                Text("Start your first roll")
                    .font(.headline)
                    .foregroundStyle(Palette.paper)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Palette.amber))
            }
        }
        .padding(24)
    }
}
