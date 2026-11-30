import SwiftUI
import UIKit

/// Renders a roll into a single tall contact-sheet image in the app's paper style,
/// ready to hand to the system share sheet as a PNG.
@MainActor
enum ContactSheetImage {
    /// The width in points the sheet is laid out at; the renderer doubles it for the PNG.
    static let canvasWidth: CGFloat = 900

    /// The roll drawn as one tall image, or nil when the sheet could not be rendered.
    static func image(for roll: Roll) -> UIImage? {
        let frames = roll.frames.sorted { $0.number < $1.number }

        let renderer = ImageRenderer(
            content: ContactSheetCard(roll: roll, frames: frames, width: canvasWidth)
        )
        // Very long rolls render at a slightly smaller scale so the bitmap stays manageable.
        renderer.scale = frames.count > 48 ? 1.5 : 2
        renderer.isOpaque = true

        return renderer.uiImage
    }

    /// Writes the roll's contact sheet to a temporary PNG and returns it, or nil on failure.
    static func file(for roll: Roll) -> URL? {
        guard let image = image(for: roll), let data = image.pngData() else { return nil }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName(for: roll))
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: - Naming

    static func fileName(for roll: Roll) -> String {
        let cleaned = roll.title
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? "Roll" : cleaned
        let shortened = base.count > 48
            ? String(base.prefix(48)).trimmingCharacters(in: .whitespaces)
            : base
        return "Rollmark \(String(format: "%02d", roll.number)) - \(shortened).png"
    }
}

// MARK: - The sheet itself

/// The whole contact sheet as one view: header, one row per frame, and a footer.
private struct ContactSheetCard: View {
    let roll: Roll
    let frames: [Frame]
    let width: CGFloat

    private var title: String {
        let trimmed = roll.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled roll" : roll.title
    }

    private var cameraLine: String {
        [roll.camera, roll.lens]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private var filmLine: String {
        var parts: [String] = []
        if !roll.filmStock.isEmpty { parts.append(roll.filmStock) }
        if !roll.iso.isEmpty { parts.append("ISO \(roll.iso)") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            if frames.isEmpty {
                Text("No frames have been logged for this roll yet.")
                    .font(.system(size: 16, design: .serif))
                    .italic()
                    .foregroundStyle(Palette.inkSecondary)
                    .padding(.vertical, 18)
            } else {
                ForEach(Array(frames.enumerated()), id: \.element.id) { index, frame in
                    if index > 0 {
                        SeparatorLine(opacity: 0.12)
                    }
                    row(for: frame)
                }
            }

            footer
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 30)
        .frame(width: width, alignment: .leading)
        .background(Palette.paper)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("ROLL \(String(format: "%02d", roll.number))")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .kerning(2)
                    .foregroundStyle(Palette.amber)

                Spacer(minLength: 0)

                Text(roll.status.rawValue.uppercased())
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .kerning(1)
                    .foregroundStyle(Palette.inkSecondary)
            }

            Text(title)
                .font(.system(size: 34, weight: .semibold, design: .serif))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)

            if !cameraLine.isEmpty {
                meta(cameraLine)
            }
            if !filmLine.isEmpty {
                meta(filmLine)
            }
            meta(roll.exposedLine)

            Rectangle()
                .fill(Palette.amber)
                .frame(height: 2.5)
                .padding(.top, 10)
        }
        .padding(.bottom, 6)
    }

    private func meta(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15, design: .monospaced))
            .foregroundStyle(Palette.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Frames

    private func row(for frame: Frame) -> some View {
        let title = displayTitle(for: frame)
        let note = frame.note.trimmingCharacters(in: .whitespacesAndNewlines)

        return HStack(alignment: .top, spacing: 16) {
            numberBadge(frame.number)

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 19, weight: .semibold, design: .serif))
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if let exposure = frame.exposureLine {
                    Text(exposure)
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.amber)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if note.isEmpty {
                    Text("No notes")
                        .font(.system(size: 15))
                        .italic()
                        .foregroundStyle(Palette.inkSecondary.opacity(0.8))
                } else {
                    Text(note)
                        .font(.system(size: 15))
                        .foregroundStyle(Palette.inkSecondary)
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 16)
    }

    private func displayTitle(for frame: Frame) -> String {
        let candidate = frame.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return candidate.isEmpty ? "Frame \(String(format: "%02d", frame.number))" : candidate
    }

    private func numberBadge(_ number: Int) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(Palette.ink)
            Text(String(format: "%02d", number))
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.paper)
        }
        .frame(width: 48, height: 36)
    }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rectangle()
                .fill(Palette.ink.opacity(0.18))
                .frame(height: 1)

            Text("Rollmark · contact sheet · \(Date().formatted(date: .abbreviated, time: .shortened))")
                .font(.system(size: 12, design: .monospaced))
                .kerning(1)
                .foregroundStyle(Palette.inkSecondary)
        }
        .padding(.top, 8)
    }
}

// MARK: - Pieces

private struct SeparatorLine: View {
    let opacity: Double

    var body: some View {
        Rectangle()
            .fill(Palette.ink.opacity(opacity))
            .frame(height: 1)
    }
}
