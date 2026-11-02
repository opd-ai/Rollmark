import SwiftUI

struct RollDetailView: View {
    @ObservedObject var store: RollStore
    let rollID: UUID

    @State private var frameBeingEdited: Frame?
    @State private var showingNewFrame = false
    @State private var showingEditRoll = false

    private var roll: Roll? {
        store.rolls.first { $0.id == rollID }
    }

    private var sortedFrames: [Frame] {
        (roll?.frames ?? []).sorted { $0.number < $1.number }
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            if let roll {
                List {
                    Section {
                        RollHeaderCard(roll: roll) {
                            showingEditRoll = true
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                    }

                    Section {
                        if sortedFrames.isEmpty {
                            VStack(spacing: 8) {
                                Text("No frames logged yet")
                                    .font(.system(.headline, design: .serif))
                                    .foregroundStyle(Palette.ink)
                                Text("Tap “Add frame \(String(format: "%02d", store.nextFrameNumber(for: roll.id)))” as you shoot.")
                                    .font(.caption)
                                    .foregroundStyle(Palette.inkSecondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                        } else {
                            ForEach(sortedFrames) { frame in
                                FrameRow(frame: frame, isLast: frame.id == sortedFrames.last?.id)
                                    .listRowBackground(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(Palette.paper)
                                    )
                                    .listRowSeparator(.hidden)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        frameBeingEdited = frame
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                        Button(role: .destructive) {
                                            withAnimation(.snappy(duration: 0.35)) {
                                                store.deleteFrame(frame.id, in: roll.id)
                                            }
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                    } header: {
                        Text("Frames")
                            .font(.system(.caption, design: .monospaced).weight(.bold))
                            .foregroundStyle(Palette.paperMuted)
                            .kerning(1)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .animation(.snappy(duration: 0.35), value: sortedFrames)
            } else {
                Text("Roll not found")
                    .foregroundStyle(Palette.paperMuted)
            }
        }
        .navigationTitle(roll.map { "\($0.number) — \($0.title)" } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingNewFrame = true
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let roll {
                Button {
                    showingNewFrame = true
                } label: {
                    Text("Add frame \(String(format: "%02d", store.nextFrameNumber(for: roll.id)))")
                        .font(.headline)
                        .foregroundStyle(Palette.paper)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 13)
                        .background(Capsule().fill(Palette.amber))
                        .shadow(color: Palette.shadow.opacity(0.6), radius: 8, y: 4)
                }
                .padding(.bottom, 8)
            }
        }
        .sheet(isPresented: $showingNewFrame) {
            if let roll {
                FrameEditorView(store: store, rollID: roll.id, frame: nil)
            }
        }
        .sheet(item: $frameBeingEdited) { frame in
            FrameEditorView(store: store, rollID: rollID, frame: frame)
        }
        .sheet(isPresented: $showingEditRoll) {
            if let roll {
                RollFormView(store: store, roll: roll)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Header card

private struct RollHeaderCard: View {
    let roll: Roll
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text("ROLL \(roll.number)")
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(Palette.amber)
                    .kerning(1)
                Spacer()
                StatusChip(status: roll.status)
            }

            Text(roll.title)
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(Palette.ink)

            detailLine(icon: "camera", text: [roll.camera, roll.lens].filter { !$0.isEmpty }.joined(separator: " · "))
            detailLine(icon: "film", text: {
                var parts: [String] = []
                if !roll.filmStock.isEmpty { parts.append(roll.filmStock) }
                if !roll.iso.isEmpty { parts.append("ISO \(roll.iso)") }
                return parts.joined(separator: " · ")
            }())

            Button(action: onEdit) {
                Label("Edit roll details", systemImage: "pencil")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.amber)
            }
            .buttonStyle(.borderless)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.5), radius: 6, y: 3)
        )
    }

    private func detailLine(icon: String, text: String) -> some View {
        Group {
            if !text.isEmpty {
                Label(text, systemImage: icon)
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkSecondary)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Frame row

private struct FrameRow: View {
    let frame: Frame
    let isLast: Bool

    private var exposureLine: String? {
        var parts: [String] = []
        if !frame.aperture.isEmpty && !frame.shutterSpeed.isEmpty {
            parts.append("\(frame.aperture) @ \(frame.shutterSpeed)")
        } else {
            if !frame.aperture.isEmpty { parts.append(frame.aperture) }
            if !frame.shutterSpeed.isEmpty { parts.append(frame.shutterSpeed) }
        }
        if !frame.metering.isEmpty { parts.append(frame.metering) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            TimelineColumn(number: frame.number, isLast: isLast)

            VStack(alignment: .leading, spacing: 4) {
                Text(frame.title.isEmpty ? "Frame \(String(format: "%02d", frame.number))" : frame.title)
                    .font(.system(.subheadline, design: .serif).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)

                if let exposureLine {
                    Label(exposureLine, systemImage: "camera.aperture")
                        .font(.system(.caption, design: .monospaced).weight(.medium))
                        .foregroundStyle(Palette.amber)
                        .lineLimit(1)
                }

                if frame.note.isEmpty {
                    Text("No notes yet")
                        .font(.caption)
                        .italic()
                        .foregroundStyle(Palette.inkSecondary)
                } else {
                    Text(frame.note)
                        .font(.caption)
                        .foregroundStyle(Palette.inkSecondary)
                        .lineLimit(3)
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Palette.inkSecondary.opacity(0.5))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
    }
}

// MARK: - Timeline column

private struct TimelineColumn: View {
    let number: Int
    let isLast: Bool

    private var lineColor: Color {
        Palette.ink.opacity(0.22)
    }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(lineColor)
                .frame(width: 1.5)
                .frame(maxHeight: .infinity)

            FrameBadge(number: number)

            if !isLast {
                Rectangle()
                    .fill(lineColor)
                    .frame(width: 1.5)
                    .frame(maxHeight: .infinity)
            }
        }
    }
}

// MARK: - Frame editor

struct FrameEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var store: RollStore
    let rollID: UUID
    let frame: Frame?

    @State private var title: String
    @State private var note: String
    @State private var shutterSpeed: String
    @State private var aperture: String
    @State private var metering: String

    init(store: RollStore, rollID: UUID, frame: Frame?) {
        self.store = store
        self.rollID = rollID
        self.frame = frame
        _title = State(initialValue: frame?.title ?? "")
        _note = State(initialValue: frame?.note ?? "")
        _shutterSpeed = State(initialValue: frame?.shutterSpeed ?? "")
        _aperture = State(initialValue: frame?.aperture ?? "")
        _metering = State(initialValue: frame?.metering ?? "")
    }

    private var frameNumber: Int {
        frame?.number ?? store.nextFrameNumber(for: rollID)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("FRAME \(String(format: "%02d", frameNumber))")
                            .font(.system(.caption, design: .monospaced).weight(.bold))
                            .foregroundStyle(Palette.amber)
                            .kerning(1)
                        Text("Title")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Palette.inkSecondary)
                        TextField("e.g. Golden hour at the pier", text: $title)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Palette.paper))
                            .foregroundStyle(Palette.ink)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Note")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Palette.inkSecondary)
                        ZStack(alignment: .topLeading) {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Palette.paper)
                            if note.isEmpty {
                                Text("What were you shooting?")
                                    .font(.body)
                                    .foregroundStyle(Palette.inkSecondary)
                                    .padding(12)
                            }
                            TextEditor(text: $note)
                                .scrollContentBackground(.hidden)
                                .foregroundStyle(Palette.ink)
                                .padding(8)
                        }
                        .frame(minHeight: 110)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("EXPOSURE")
                            .font(.system(.caption, design: .monospaced).weight(.bold))
                            .foregroundStyle(Palette.amber)
                            .kerning(1)

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Shutter")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(Palette.inkSecondary)
                                TextField("1/250", text: $shutterSpeed)
                                    .autocorrectionDisabled()
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.paper))
                                    .foregroundStyle(Palette.ink)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Aperture")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(Palette.inkSecondary)
                                TextField("f/8", text: $aperture)
                                    .autocorrectionDisabled()
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.paper))
                                    .foregroundStyle(Palette.ink)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Metering note")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Palette.inkSecondary)
                            TextField("e.g. +1 for highlights", text: $metering)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Palette.paper))
                                .foregroundStyle(Palette.ink)
                        }
                    }

                    Spacer()

                    if frame != nil {
                        Button(role: .destructive) {
                            store.deleteFrame(frame!.id, in: rollID)
                            dismiss()
                        } label: {
                            Label("Delete frame", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Palette.paper))
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("Frame \(String(format: "%02d", frameNumber))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func save() {
        var saved = frame ?? Frame(number: frameNumber, title: "")
        saved.title = title
        saved.note = note
        saved.shutterSpeed = shutterSpeed
        saved.aperture = aperture
        saved.metering = metering
        if frame == nil {
            store.addFrame(saved, to: rollID)
        } else {
            store.updateFrame(saved, in: rollID)
        }
        dismiss()
    }
}