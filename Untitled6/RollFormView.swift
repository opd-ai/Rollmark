import SwiftUI

struct RollFormView: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var store: RollStore
    let existingRoll: Roll?

    @State private var title: String
    @State private var camera: String
    @State private var lens: String
    @State private var filmStock: String
    @State private var iso: String
    @State private var status: DevelopmentStatus

    private let cameraPicks = ["Nikon FM2", "Canon AE-1", "Pentax K1000", "Leica M6"]
    private let stockPicks = ["Portra 400", "Tri-X 400", "Ektar 100", "HP5 Plus"]
    private let isoPicks = ["50", "100", "200", "400", "800"]

    init(store: RollStore, roll: Roll? = nil) {
        self.store = store
        self.existingRoll = roll
        _title = State(initialValue: roll?.title ?? "")
        _camera = State(initialValue: roll?.camera ?? "")
        _lens = State(initialValue: roll?.lens ?? "")
        _filmStock = State(initialValue: roll?.filmStock ?? "")
        _iso = State(initialValue: roll?.iso ?? "")
        _status = State(initialValue: roll?.status ?? .fresh)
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

    private func save() {
        if var roll = existingRoll {
            roll.title = title
            roll.camera = camera
            roll.lens = lens
            roll.filmStock = filmStock
            roll.iso = iso
            roll.status = status
            store.update(roll)
        } else {
            let roll = Roll(
                number: store.nextRollNumber(),
                title: title,
                camera: camera,
                lens: lens,
                filmStock: filmStock,
                iso: iso,
                status: status
            )
            store.add(roll)
        }
        dismiss()
    }
}

// MARK: - Form building blocks

private struct FormCard<Content: View>: View {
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

private struct LabeledField<Field: View>: View {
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