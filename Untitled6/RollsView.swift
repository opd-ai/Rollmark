import SwiftUI

struct RollsView: View {
    @StateObject private var store = RollStore()
    @State private var showingNewRoll = false
    @State private var rollPendingDeletion: Roll?

    private var sortedRolls: [Roll] {
        store.rolls.sorted { a, b in
            if a.progressOrder != b.progressOrder {
                return a.progressOrder < b.progressOrder
            }
            return a.createdAt > b.createdAt
        }
    }

    private var inProgressCount: Int {
        store.rolls.filter(\.isInProgress).count
    }

    private var summaryLine: String {
        let rollWord = store.rolls.count == 1 ? "roll" : "rolls"
        return "\(store.rolls.count) \(rollWord) · \(inProgressCount) in progress"
    }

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
                            ForEach(sortedRolls) { roll in
                                NavigationLink(value: roll.id) {
                                    RollCard(roll: roll)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        rollPendingDeletion = roll
                                    } label: {
                                        Label("Delete roll", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }
            }
            .navigationTitle("Rolls")
            .toolbar {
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
                RollFormView(store: store)
            }
            .navigationDestination(for: UUID.self) { rollID in
                RollDetailView(store: store, rollID: rollID)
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

            VStack(alignment: .trailing, spacing: 8) {
                StatusChip(status: roll.status)
                Text(roll.frames.isEmpty ? "No frames" : "\(roll.frames.count) frames")
                    .font(.caption)
                    .foregroundStyle(Palette.inkSecondary)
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