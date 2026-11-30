import SwiftUI
import UIKit

// MARK: - Exported file

/// A file on disk that is ready to hand to the share sheet.
struct ExportedFile: Identifiable {
    let id = UUID()
    let url: URL
}

// MARK: - Share sheet

/// Thin wrapper so a file URL can be shared straight from the system share sheet.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - CSV export

/// Builds the archive file for a roll or for the whole library.
enum RollCSV {
    static let columns = ["Roll", "Camera", "Lens", "Stock", "ISO", "Frame", "Title", "Note", "Exposure"]

    static func libraryFile(rolls: [Roll]) -> URL? {
        guard !rolls.isEmpty else { return nil }
        return write(make(rolls: rolls), named: "Rollmark library.csv")
    }

    static func rollFile(_ roll: Roll) -> URL? {
        write(make(rolls: [roll]), named: fileName(for: roll))
    }

    /// One CSV document: a header row, then one row per frame, oldest roll first.
    static func make(rolls: [Roll]) -> String {
        var lines = [columns.map(escape).joined(separator: ",")]

        for roll in rolls.sorted(by: { $0.number < $1.number }) {
            let frames = roll.frames.sorted { $0.number < $1.number }

            if frames.isEmpty {
                // Keep rolls without frames in the archive, with their details intact.
                lines.append(fields(for: roll, frame: nil).map(escape).joined(separator: ","))
            } else {
                for frame in frames {
                    lines.append(fields(for: roll, frame: frame).map(escape).joined(separator: ","))
                }
            }
        }

        return lines.joined(separator: "\r\n") + "\r\n"
    }

    private static func fields(for roll: Roll, frame: Frame?) -> [String] {
        let title = roll.title.trimmingCharacters(in: .whitespacesAndNewlines)
        var rollLabel = "Roll \(String(format: "%02d", roll.number))"
        if !title.isEmpty {
            rollLabel += " — \(title)"
        }

        return [
            rollLabel,
            roll.camera,
            roll.lens,
            roll.filmStock,
            roll.iso,
            frame.map { String($0.number) } ?? "",
            frame?.title ?? "",
            frame?.note ?? "",
            frame?.exposureLine ?? ""
        ]
    }

    private static func escape(_ value: String) -> String {
        let normalized = value.replacingOccurrences(of: "\r\n", with: "\n")
        let needsQuotes = normalized.contains { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }
        guard needsQuotes else { return normalized }
        return "\"" + normalized.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func fileName(for roll: Roll) -> String {
        let cleaned = roll.title
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? "Roll" : cleaned
        let shortened = base.count > 48
            ? String(base.prefix(48)).trimmingCharacters(in: .whitespaces)
            : base
        return "Rollmark \(String(format: "%02d", roll.number)) - \(shortened).csv"
    }

    private static func write(_ csv: String, named name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try Data(csv.utf8).write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
