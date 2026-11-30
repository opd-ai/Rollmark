import SwiftUI

// MARK: - Settings screen

/// The defaults a new roll opens with, and the two capture feedback switches.
struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var gear: GearStore

    /// Whether the capacity comes from the custom field rather than a 36 / 24 / 12 chip.
    @State private var isCustomCapacity = false
    @State private var customCapacityText = ""
    @FocusState private var customCapacityFocused: Bool

    /// The statuses a new roll can start as.
    private let startStatusChoices: [DevelopmentStatus] = [.fresh, .shot]

    private var defaultPreset: GearPreset? {
        settings.defaultPreset(in: gear.presets)
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            ScrollView {
                LazyVStack(spacing: 12) {
                    NewRollPreviewCard(
                        capacity: settings.defaultCapacity,
                        status: settings.defaultStatus,
                        preset: defaultPreset
                    )

                    FormCard(title: "Roll defaults") {
                        capacitySection

                        sectionDivider

                        statusSection

                        sectionDivider

                        gearSection
                    }

                    FormCard(title: "Capture feedback") {
                        feedbackRow(
                            title: "Shutter haptics",
                            detail: "A short tap each time the shutter logs a frame.",
                            isOn: $settings.shutterHapticsEnabled
                        )

                        sectionDivider

                        feedbackRow(
                            title: "Saved confirmation",
                            detail: "A small pill naming the frame after it is saved.",
                            isOn: $settings.savedConfirmationEnabled
                        )
                    }

                    Text("Kept on this device. Rolls you have already logged are left as they are.")
                        .font(.caption2)
                        .foregroundStyle(Palette.paperMuted.opacity(0.75))
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                        .padding(.horizontal, 24)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadCustomState)
        .tint(Palette.amber)
        .preferredColorScheme(.dark)
    }

    // MARK: Capacity

    private var capacitySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            fieldLabel("Exposures per roll")

            HStack(spacing: 8) {
                ForEach(SettingsStore.capacityChoices, id: \.self) { value in
                    ChoiceChip(
                        title: "\(value)",
                        isOn: !isCustomCapacity && settings.defaultCapacity == value
                    ) {
                        withAnimation(.snappy(duration: 0.2)) {
                            isCustomCapacity = false
                            customCapacityText = ""
                            customCapacityFocused = false
                            settings.defaultCapacity = value
                        }
                    }
                }

                ChoiceChip(title: "Custom", isOn: isCustomCapacity) {
                    withAnimation(.snappy(duration: 0.2)) {
                        isCustomCapacity = true
                        if customCapacityText.isEmpty {
                            customCapacityText = String(settings.defaultCapacity)
                        }
                        customCapacityFocused = true
                    }
                }

                Spacer(minLength: 0)
            }

            if isCustomCapacity {
                customCapacityField
            }
        }
    }

    private var customCapacityField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("e.g. 30", text: $customCapacityText)
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(Palette.ink)
                    .tint(Palette.amber)
                    .keyboardType(.numberPad)
                    .focused($customCapacityFocused)
                    .onChange(of: customCapacityText) { _, newValue in
                        applyCustomCapacity(newValue)
                    }

                Text("exposures")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.inkSecondary)
                    .kerning(0.8)
                    .textCase(.uppercase)
                    .fixedSize()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Palette.ink.opacity(0.06)))

            Text("Any number from 1 to 999.")
                .font(.caption2)
                .foregroundStyle(Palette.inkSecondary.opacity(0.8))
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    /// Reads the saved capacity back into the custom field when it isn't one of the chips.
    private func loadCustomState() {
        let isPreset = SettingsStore.capacityChoices.contains(settings.defaultCapacity)
        isCustomCapacity = !isPreset
        customCapacityText = isPreset ? "" : String(settings.defaultCapacity)
    }

    private func applyCustomCapacity(_ text: String) {
        let digits = String(text.filter(\.isNumber).prefix(3))
        if digits != text {
            customCapacityText = digits
        }

        guard let value = Int(digits), value > 0 else { return }
        settings.defaultCapacity = SettingsStore.clampCapacity(value)
    }

    // MARK: Status

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            fieldLabel("Status a new roll starts with")

            HStack(spacing: 8) {
                ForEach(startStatusChoices) { option in
                    StatusChoiceCard(
                        status: option,
                        isOn: settings.defaultStatus == option
                    ) {
                        withAnimation(.snappy(duration: 0.2)) {
                            settings.defaultStatus = option
                        }
                    }
                }
            }
        }
    }

    // MARK: Default gear

    private var gearSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            fieldLabel("Default gear")

            if gear.presets.isEmpty {
                Text("No presets yet. Save a camera and lens on the Gear screen to fill in a new roll in one tap.")
                    .font(.caption)
                    .foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ChoiceChip(title: "None", isOn: defaultPreset == nil) {
                            withAnimation(.snappy(duration: 0.2)) {
                                settings.defaultPresetID = nil
                            }
                        }

                        ForEach(gear.presets) { preset in
                            ChoiceChip(
                                title: preset.name,
                                isOn: settings.defaultPresetID == preset.id,
                                icon: "camera.aperture"
                            ) {
                                withAnimation(.snappy(duration: 0.2)) {
                                    settings.defaultPresetID = preset.id
                                }
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }

                if let preset = defaultPreset {
                    Text(presetDetail(preset))
                        .font(.caption)
                        .foregroundStyle(Palette.inkSecondary)
                        .lineLimit(2)
                }
            }
        }
    }

    /// "Nikon FM2 · 50mm f/1.8 · Portra 400 · ISO 400"
    private func presetDetail(_ preset: GearPreset) -> String {
        [preset.equipmentLine, preset.filmLine]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    // MARK: Shared pieces

    private var sectionDivider: some View {
        Rectangle()
            .fill(Palette.ink.opacity(0.10))
            .frame(height: 1)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(Palette.inkSecondary)
    }

    private func feedbackRow(title: String, detail: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.ink)

                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Toggle(title, isOn: isOn)
                .labelsHidden()
                .tint(Palette.amber)
                .accessibilityLabel(title)
        }
    }
}

// MARK: - Preview card

/// What a new roll will look like the moment it opens.
private struct NewRollPreviewCard: View {
    let capacity: Int
    let status: DevelopmentStatus
    let preset: GearPreset?

    /// "Nikon FM2 · 50mm f/1.8 · Portra 400 · ISO 400", when the preset has any of it filled in.
    private var presetDetail: String? {
        guard let preset else { return nil }
        let detail = [preset.equipmentLine, preset.filmLine]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        return detail.isEmpty ? nil : detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("NEW ROLLS START AS")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.amber)
                .kerning(1)

            HStack(alignment: .center, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(capacity)")
                        .font(.system(.largeTitle, design: .serif).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .contentTransition(.numericText())

                    Text("exposures")
                        .font(.subheadline)
                        .foregroundStyle(Palette.inkSecondary)
                }

                Spacer(minLength: 8)

                StatusChip(status: status)
            }

            Rectangle()
                .fill(Palette.ink.opacity(0.12))
                .frame(height: 1)

            if let preset {
                VStack(alignment: .leading, spacing: 3) {
                    Label(preset.name.isEmpty ? "Gear preset" : preset.name, systemImage: "camera")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)

                    if let presetDetail {
                        Text(presetDetail)
                            .font(.caption)
                            .foregroundStyle(Palette.inkSecondary)
                            .lineLimit(2)
                    }
                }
                .accessibilityElement(children: .combine)
            } else {
                Label("No default gear", systemImage: "camera")
                    .font(.subheadline)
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
        .animation(.snappy(duration: 0.25), value: capacity)
        .animation(.snappy(duration: 0.25), value: status)
    }
}

// MARK: - Choice pieces

private struct ChoiceChip: View {
    let title: String
    let isOn: Bool
    var icon: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .semibold))
                }

                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                Capsule().fill(isOn ? Palette.amber.opacity(0.2) : Palette.ink.opacity(0.06))
            )
            .overlay(
                Capsule().strokeBorder(
                    isOn ? Palette.amber.opacity(0.55) : Palette.ink.opacity(0.12),
                    lineWidth: 1
                )
            )
            .foregroundStyle(isOn ? Palette.amber : Palette.inkSecondary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

private struct StatusChoiceCard: View {
    let status: DevelopmentStatus
    let isOn: Bool
    let action: () -> Void

    private var detail: String {
        switch status {
        case .fresh: return "Still loaded"
        case .shot: return "Ready to develop"
        default: return ""
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(status.color)
                        .frame(width: 7, height: 7)

                    Text(status.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }

                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(isOn ? status.color.opacity(0.85) : Palette.inkSecondary)
            }
            .foregroundStyle(isOn ? status.color : Palette.inkSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isOn ? status.color.opacity(0.14) : Palette.ink.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isOn ? status.color.opacity(0.5) : Palette.ink.opacity(0.10), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(status.rawValue), \(detail)")
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}
