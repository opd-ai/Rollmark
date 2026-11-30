import SwiftUI

struct RollFormView: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var store: RollStore
    @ObservedObject var gear: GearStore
    let existingRoll: Roll?

    @State private var title: String
    @State private var camera: String
    @State private var lens: String
    @State private var filmStock: String
    @State private var iso: String
    @State private var capacity: String
    @State private var status: DevelopmentStatus

    private let cameraPicks = ["Nikon FM2", "Canon AE-1", "Pentax K1000", "Leica M6"]
    private let stockPicks = ["Portra 400", "Tri-X 400", "Ektar 100", "HP5 Plus"]
    private let isoPicks = ["50", "100", "200", "400", "800"]
    private let capacityPicks = ["12", "24", "36"]

    init(store: RollStore, gear: GearStore, settings: SettingsStore, roll: Roll? = nil) {
        self.store = store
        self.gear = gear
        self.existingRoll = roll

        // A new roll opens carrying the defaults chosen in Settings; an edited roll keeps its own.
        let preset = roll == nil ? settings.defaultPreset(in: gear.presets) : nil

        _title = State(initialValue: roll?.title ?? "")
        _camera = State(initialValue: roll?.camera ?? preset?.camera ?? "")
        _lens = State(initialValue: roll?.lens ?? preset?.lens ?? "")
        _filmStock = State(initialValue: roll?.filmStock ?? preset?.filmStock ?? "")
        _iso = State(initialValue: roll?.iso ?? preset?.iso ?? "")
        _capacity = State(initialValue: String(roll?.capacity ?? settings.defaultCapacity))
        _status = State(initialValue: roll?.status ?? settings.defaultStatus)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        FormCard(title: "Roll") {
                            LabeledField("Title *") {
                                TextField("e.g. Coast trip", text: $title)
                                    .font(.body)
                            }

                            HStack(spacing: 8) {
                                ForEach(DevelopmentStatus.allCases) { option in
                                    Button {
                                        withAnimation(.snappy) { status = option }
                                    } label: {
                                        Text(option.rawValue)
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.7)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(
                                                Capsule().fill(status == option ? option.color.opacity(0.18) : Palette.ink.opacity(0.06))
                                            )
                                            .overlay(
                                                Capsule().strokeBorder(status == option ? option.color.opacity(0.5) : .clear, lineWidth: 1)
                                            )
                                            .foregroundStyle(status == option ? option.color : Palette.inkSecondary)
                                    }
                                }
                            }
                        }

                        FormCard(title: "Camera & lens") {
                            if !gear.presets.isEmpty {
                                VStack(alignment: .leading, spacing: 7) {
                                    Text("PRESETS")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(Palette.inkSecondary.opacity(0.75))
                                        .kerning(1)

                                    PresetChipsRow(
                                        presets: gear.presets,
                                        camera: camera,
                                        lens: lens
                                    ) { preset in
                                        applyPreset(preset)
                                    }
                                }
                            }

                            LabeledField("Camera") {
                                TextField("e.g. Nikon FM2", text: $camera)
                            }
                            QuickPicks(options: cameraPicks, value: $camera)

                            LabeledField("Lens") {
                                TextField("e.g. 50mm f/1.8", text: $lens)
                            }
                        }

                        FormCard(title: "Film") {
                            LabeledField("Film stock") {
                                TextField("e.g. Portra 400", text: $filmStock)
                            }
                            QuickPicks(options: stockPicks, value: $filmStock)

                            LabeledField("ISO") {
                                TextField("e.g. 400", text: $iso)
                                    .keyboardType(.numberPad)
                            }
                            QuickPicks(options: isoPicks, value: $iso)

                            LabeledField("Exposures per roll") {
                                TextField("e.g. 36", text: $capacity)
                                    .keyboardType(.numberPad)
                            }
                            QuickPicks(options: capacityPicks, value: $capacity)
                        }

                        Button(action: save) {
                            Text(existingRoll == nil ? "Start roll" : "Save changes")
                                .font(.headline)
                                .foregroundStyle(Palette.paper)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(RoundedRectangle(cornerRadius: 12).fill(title.isEmpty ? Palette.ink.opacity(0.3) : Palette.amber))
                        }
                        .disabled(title.isEmpty)
                    }
                    .padding(16)
                }
            }
            .navigationTitle(existingRoll == nil ? "New Roll" : "Edit Roll")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    /// Any positive number typed freely; a blank or unreadable field falls back to 36.
    private var capacityValue: Int {
        let trimmed = capacity.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let typed = Int(trimmed), typed > 0 else { return Roll.defaultCapacity }
        return min(typed, 999)
    }

    private func save() {
        if var roll = existingRoll {
            roll.title = title
            roll.camera = camera
            roll.lens = lens
            roll.filmStock = filmStock
            roll.iso = iso
            roll.status = status
            roll.capacity = capacityValue

            // A roll in the tank or already scanned has no development left to be reminded of.
            if status == .developing || status == .scanned {
                roll.reminderDate = nil
                RollReminders.cancel(for: roll.id)
            }

            store.update(roll)
        } else {
            let roll = Roll(
                number: store.nextRollNumber(),
                title: title,
                camera: camera,
                lens: lens,
                filmStock: filmStock,
                iso: iso,
                status: status,
                capacity: capacityValue
            )
            store.add(roll)
        }
        dismiss()
    }

    private func applyPreset(_ preset: GearPreset) {
        withAnimation(.snappy) {
            camera = preset.camera
            lens = preset.lens
            if !preset.filmStock.isEmpty { filmStock = preset.filmStock }
            if !preset.iso.isEmpty { iso = preset.iso }
        }
    }
}

// MARK: - Preset chips

private struct PresetChipsRow: View {
    let presets: [GearPreset]
    let camera: String
    let lens: String
    let onPick: (GearPreset) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(presets) { preset in
                    chip(for: preset)
                }
            }
            .padding(.vertical, 1)
        }
    }

    private func chip(for preset: GearPreset) -> some View {
        let isActive = preset.isApplied(toCamera: camera, lens: lens)

        return Button {
            onPick(preset)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "camera.aperture")
                    .font(.system(size: 10, weight: .semibold))

                Text(preset.name)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                Capsule().fill(isActive ? Palette.amber.opacity(0.2) : Palette.ink.opacity(0.06))
            )
            .overlay(
                Capsule().strokeBorder(
                    isActive ? Palette.amber.opacity(0.55) : Palette.ink.opacity(0.12),
                    lineWidth: 1
                )
            )
            .foregroundStyle(isActive ? Palette.amber : Palette.inkSecondary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Form building blocks

struct FormCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.uppercased())
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Palette.amber)
                .kerning(1)

            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.5), radius: 6, y: 3)
        )
    }
}

struct LabeledField<Field: View>: View {
    let label: String
    @ViewBuilder let field: Field

    init(_ label: String, @ViewBuilder field: () -> Field) {
        self.label = label
        self.field = field()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(Palette.inkSecondary)
            field
        }
    }
}

private struct QuickPicks: View {
    let options: [String]
    @Binding var value: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { option in
                    Button(option) {
                        withAnimation(.snappy) { value = option }
                    }
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(value == option ? Palette.amber.opacity(0.2) : Palette.ink.opacity(0.06)))
                    .overlay(Capsule().strokeBorder(value == option ? Palette.amber.opacity(0.5) : .clear, lineWidth: 1))
                    .foregroundStyle(value == option ? Palette.amber : Palette.inkSecondary)
                }
            }
        }
    }
}