import SwiftUI

// MARK: - Gear screen

struct GearView: View {
    @ObservedObject var gear: GearStore

    @State private var editor: GearPresetEditorTarget?
    @State private var presetPendingDeletion: GearPreset?

    private var cameraCount: Int {
        Set(gear.presets.map(\.camera).filter { !$0.isEmpty }).count
    }

    private var stockCount: Int {
        Set(gear.presets.map(\.filmStock).filter { !$0.isEmpty }).count
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            if gear.presets.isEmpty {
                EmptyGearView {
                    editor = .new
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        GearSummaryCard(
                            presetCount: gear.presets.count,
                            cameraCount: cameraCount,
                            stockCount: stockCount
                        )

                        ForEach(gear.presets) { preset in
                            GearPresetCard(preset: preset) {
                                editor = .existing(preset)
                            }
                            .contextMenu {
                                Button {
                                    editor = .existing(preset)
                                } label: {
                                    Label("Edit preset", systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    presetPendingDeletion = preset
                                } label: {
                                    Label("Delete preset", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .animation(.snappy(duration: 0.3), value: gear.presets)
                }
            }
        }
        .navigationTitle("Gear")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editor = .new
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel("Add preset")
            }
        }
        .sheet(item: $editor) { target in
            GearPresetFormView(gear: gear, preset: target.preset)
        }
        .confirmationDialog(
            "Delete this preset?",
            isPresented: Binding(
                get: { presetPendingDeletion != nil },
                set: { if !$0 { presetPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete preset", role: .destructive) {
                if let preset = presetPendingDeletion {
                    gear.delete(preset)
                }
                presetPendingDeletion = nil
            }
            Button("Cancel", role: .cancel) {
                presetPendingDeletion = nil
            }
        } message: {
            Text("Rolls already filled in with it keep their camera, lens and film.")
        }
        .tint(Palette.amber)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Sheet target

private enum GearPresetEditorTarget: Identifiable {
    case new
    case existing(GearPreset)

    var id: String {
        switch self {
        case .new: return "new"
        case .existing(let preset): return preset.id.uuidString
        }
    }

    var preset: GearPreset? {
        switch self {
        case .new: return nil
        case .existing(let preset): return preset
        }
    }
}

// MARK: - Summary card

private struct GearSummaryCard: View {
    let presetCount: Int
    let cameraCount: Int
    let stockCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 0) {
                summaryStat(value: presetCount, label: presetCount == 1 ? "Preset" : "Presets")
                separator
                summaryStat(value: cameraCount, label: cameraCount == 1 ? "Camera" : "Cameras")
                separator
                summaryStat(value: stockCount, label: stockCount == 1 ? "Stock" : "Stocks")
                Spacer(minLength: 0)
            }

            Rectangle()
                .fill(Palette.ink.opacity(0.12))
                .frame(height: 1)

            Text("Tap a preset when you fill in a roll to set camera, lens and film in one go.")
                .font(.caption)
                .foregroundStyle(Palette.inkSecondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(GearPaperCard())
    }

    private var separator: some View {
        Rectangle()
            .fill(Palette.ink.opacity(0.12))
            .frame(width: 1, height: 30)
            .padding(.horizontal, 16)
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

// MARK: - Preset card

private struct GearPresetCard: View {
    let preset: GearPreset
    let onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Palette.ink)
                    Image(systemName: "camera")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.amber)
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 5) {
                    Text(preset.name)
                        .font(.system(.title3, design: .serif).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if !preset.equipmentLine.isEmpty {
                        Label(preset.equipmentLine, systemImage: "camera.aperture")
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkSecondary)
                            .lineLimit(1)
                    }

                    if !preset.filmLine.isEmpty {
                        Label(preset.filmLine, systemImage: "film")
                            .font(.caption)
                            .foregroundStyle(Palette.inkSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                Image(systemName: "pencil")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.amber)
                    .padding(8)
                    .background(Circle().fill(Palette.amber.opacity(0.14)))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(GearPaperCard())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Edit preset \(preset.name)")
    }
}

// MARK: - Preset editor

private struct GearPresetFormView: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var gear: GearStore
    let existingPreset: GearPreset?

    @State private var name: String
    @State private var camera: String
    @State private var lens: String
    @State private var filmStock: String
    @State private var iso: String
    @State private var showingDelete = false

    init(gear: GearStore, preset: GearPreset? = nil) {
        self.gear = gear
        self.existingPreset = preset
        _name = State(initialValue: preset?.name ?? "")
        _camera = State(initialValue: preset?.camera ?? "")
        _lens = State(initialValue: preset?.lens ?? "")
        _filmStock = State(initialValue: preset?.filmStock ?? "")
        _iso = State(initialValue: preset?.iso ?? "")
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !camera.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        FormCard(title: "Preset") {
                            LabeledField("Preset name *") {
                                TextField("e.g. Weekend kit", text: $name)
                                    .font(.body)
                            }
                        }

                        FormCard(title: "Camera & lens") {
                            LabeledField("Camera *") {
                                TextField("e.g. Nikon FM2", text: $camera)
                            }

                            LabeledField("Lens") {
                                TextField("e.g. 50mm f/1.8", text: $lens)
                            }
                        }

                        FormCard(title: "Default film (optional)") {
                            LabeledField("Film stock") {
                                TextField("e.g. Portra 400", text: $filmStock)
                            }

                            LabeledField("ISO") {
                                TextField("e.g. 400", text: $iso)
                                    .keyboardType(.numberPad)
                            }
                        }

                        Button(action: save) {
                            Text(existingPreset == nil ? "Save preset" : "Save changes")
                                .font(.headline)
                                .foregroundStyle(Palette.paper)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(canSave ? Palette.amber : Palette.ink.opacity(0.3))
                                )
                        }
                        .disabled(!canSave)

                        if existingPreset != nil {
                            deleteButton
                        }
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(existingPreset == nil ? "New preset" : "Edit preset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(Palette.amber)
        .confirmationDialog("Delete this preset?", isPresented: $showingDelete, titleVisibility: .visible) {
            Button("Delete preset", role: .destructive) {
                if let preset = existingPreset {
                    gear.delete(preset)
                }
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Rolls already filled in with it keep their camera, lens and film.")
        }
    }

    private var deleteButton: some View {
        Button {
            showingDelete = true
        } label: {
            Text("Delete preset")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(red: 0.78, green: 0.30, blue: 0.24))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color(red: 0.78, green: 0.30, blue: 0.24).opacity(0.5), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCamera = camera.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLens = lens.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedStock = filmStock.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedISO = iso.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedName.isEmpty, !trimmedCamera.isEmpty else { return }

        if var preset = existingPreset {
            preset.name = trimmedName
            preset.camera = trimmedCamera
            preset.lens = trimmedLens
            preset.filmStock = trimmedStock
            preset.iso = trimmedISO
            gear.update(preset)
        } else {
            gear.add(
                GearPreset(
                    name: trimmedName,
                    camera: trimmedCamera,
                    lens: trimmedLens,
                    filmStock: trimmedStock,
                    iso: trimmedISO
                )
            )
        }

        dismiss()
    }
}

// MARK: - Empty state

private struct EmptyGearView: View {
    let onAdd: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "camera")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Palette.amber)

            Text("Your gear, ready to go")
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(Palette.paper)
                .multilineTextAlignment(.center)

            Text("Save a camera and lens — with a film stock and ISO if you like — then fill in a new roll with a single tap.")
                .font(.subheadline)
                .foregroundStyle(Palette.paperMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 290)

            Button(action: onAdd) {
                Text("Add your first preset")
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

// MARK: - Shared pieces

private struct GearPaperCard: ViewModifier {
    func body(content: Content) -> some View {
        content.background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.5), radius: 6, y: 3)
        )
    }
}
