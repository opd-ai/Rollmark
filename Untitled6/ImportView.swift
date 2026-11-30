import SwiftUI
import UniformTypeIdentifiers

// MARK: - Parsed file

/// One frame read out of an imported file, before it becomes a `Frame`.
struct ImportedFrame {
    let number: Int
    let title: String
    let note: String
    let aperture: String
    let shutterSpeed: String
    let metering: String
}

/// One roll read out of an imported file, with the number it will take in the library.
struct ImportedRoll: Identifiable {
    let id = UUID()
    let number: Int
    let title: String
    let camera: String
    let lens: String
    let filmStock: String
    let iso: String
    let frames: [ImportedFrame]

    var equipmentLine: String {
        [camera, lens].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var filmLine: String {
        var parts: [String] = []
        if !filmStock.isEmpty { parts.append(filmStock) }
        if !iso.isEmpty { parts.append("ISO \(iso)") }
        return parts.joined(separator: " · ")
    }

    /// "Nikon FM2 · 50mm f/1.8 · Portra 400 · ISO 400"
    var detailLine: String {
        [equipmentLine, filmLine].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var frameCountLabel: String {
        frames.count == 1 ? "1 frame" : "\(frames.count) frames"
    }
}

/// Everything a chosen file turned into: the rolls, the frames, and the rows that were skipped.
struct ImportedLog {
    let fileName: String
    let rolls: [ImportedRoll]
    let skippedRows: [Int]

    var totalFrames: Int {
        rolls.reduce(0) { $0 + $1.frames.count }
    }
}

/// What an import did, shown as a short summary once it has happened.
struct ImportOutcome {
    let rollCount: Int
    let frameCount: Int
    let skippedRows: [Int]
}

/// A file that could not be read, explained in the app's own words.
struct ImportProblem: Error {
    let title: String
    let message: String
}

// MARK: - CSV reading

enum ImportReader {
    static let contentTypes: [UTType] = [.commaSeparatedText, .plainText, .text]

    /// Text from the file's bytes, trying the encodings a CSV turns up in.
    static func decode(_ data: Data) -> String? {
        if let text = String(data: data, encoding: .utf8) { return stripBOM(text) }
        if let text = String(data: data, encoding: .utf16) { return stripBOM(text) }
        if let text = String(data: data, encoding: .windowsCP1252) { return stripBOM(text) }
        return String(data: data, encoding: .isoLatin1).map(stripBOM)
    }

    /// Reads a Rollmark export, or any file whose header row matches its columns.
    static func read(text: String, fileName: String, existingNumbers: [Int]) throws -> ImportedLog {
        let rows = rows(from: text)

        guard let headerIndex = rows.firstIndex(where: { row in
            row.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        }) else {
            throw ImportProblem(
                title: "The file is empty",
                message: "There was nothing to read in “\(fileName)”. Choose a CSV exported from Rollmark."
            )
        }

        let mapping = columnMap(for: rows[headerIndex])

        guard let rollColumn = mapping[.roll] else {
            throw ImportProblem(
                title: "Not a Rollmark file",
                message: "“\(fileName)” has no Roll column. Rollmark exports start with a header row of \(RollCSV.columns.joined(separator: ", "))."
            )
        }

        guard mapping.count >= 2 else {
            throw ImportProblem(
                title: "Not a Rollmark file",
                message: "“\(fileName)” only has a \(rows[headerIndex][rollColumn]) column. It needs the frame columns Rollmark writes on export."
            )
        }

        var groups: [String: RollGroup] = [:]
        var order: [String] = []
        var skippedRows: [Int] = []

        for index in rows.index(after: headerIndex)..<rows.endIndex {
            let row = rows[index]
            let line = index + 1

            let isBlank = row.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
            if isBlank { continue }

            let label = value(.roll, in: row, mapping: mapping)
                .trimmingCharacters(in: .whitespacesAndNewlines)

            guard !label.isEmpty else {
                skippedRows.append(line)
                continue
            }

            let key = label.lowercased()
            if groups[key] == nil {
                let parts = rollLabelParts(label)
                groups[key] = RollGroup(label: label, number: parts.number, title: parts.title)
                order.append(key)
            }

            var group = groups[key]!

            if group.camera.isEmpty { group.camera = value(.camera, in: row, mapping: mapping) }
            if group.lens.isEmpty { group.lens = value(.lens, in: row, mapping: mapping) }
            if group.filmStock.isEmpty { group.filmStock = value(.stock, in: row, mapping: mapping) }
            if group.iso.isEmpty { group.iso = value(.iso, in: row, mapping: mapping) }

            let frameCell = value(.frame, in: row, mapping: mapping)
            let title = value(.title, in: row, mapping: mapping)
            let note = value(.note, in: row, mapping: mapping)
            let exposure = value(.exposure, in: row, mapping: mapping)
            let hasNote = !title.isEmpty || !note.isEmpty || !exposure.isEmpty

            if !frameCell.isEmpty {
                guard let parsed = frameNumber(from: frameCell), !group.usedNumbers.contains(parsed) else {
                    skippedRows.append(line)
                    groups[key] = group
                    continue
                }

                group.usedNumbers.insert(parsed)
                group.frames.append(frame(number: parsed, title: title, note: note, exposure: exposure))
            } else if hasNote {
                var nextNumber = (group.frames.map(\.number).max() ?? 0) + 1
                while group.usedNumbers.contains(nextNumber) { nextNumber += 1 }

                group.usedNumbers.insert(nextNumber)
                group.frames.append(frame(number: nextNumber, title: title, note: note, exposure: exposure))
            }

            groups[key] = group
        }

        // Numbers already in the library are kept for the rolls that carry a free one of their own.
        var used = Set(existingNumbers.filter { $0 > 0 })
        var nextNumber = (used.max() ?? 0) + 1
        var importedRolls: [ImportedRoll] = []

        for key in order {
            guard let group = groups[key] else { continue }

            let finalNumber: Int
            if let preferred = group.number, preferred > 0, !used.contains(preferred) {
                finalNumber = preferred
            } else {
                while used.contains(nextNumber) { nextNumber += 1 }
                finalNumber = nextNumber
            }
            used.insert(finalNumber)

            importedRolls.append(
                ImportedRoll(
                    number: finalNumber,
                    title: group.title,
                    camera: group.camera,
                    lens: group.lens,
                    filmStock: group.filmStock,
                    iso: group.iso,
                    frames: group.frames.sorted { $0.number < $1.number }
                )
            )
        }

        guard !importedRolls.isEmpty else {
            throw ImportProblem(
                title: "No rolls found",
                message: "“\(fileName)” has the right header row but no rolls after it."
            )
        }

        return ImportedLog(fileName: fileName, rolls: importedRolls, skippedRows: skippedRows)
    }

    // MARK: Rows

    /// Splits CSV text into rows of fields, honouring quoted commas, quotes and line breaks.
    private static func rows(from text: String) -> [[String]] {
        let characters = Array(text)
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var index = 0

        while index < characters.count {
            let character = characters[index]

            if inQuotes {
                if character == "\"" {
                    if index + 1 < characters.count && characters[index + 1] == "\"" {
                        field.append("\"")
                        index += 2
                        continue
                    }
                    inQuotes = false
                    index += 1
                    continue
                }
                field.append(character)
                index += 1
                continue
            }

            switch character {
            case "\"":
                inQuotes = true
                index += 1
            case ",":
                row.append(field)
                field = ""
                index += 1
            case "\r":
                row.append(field)
                field = ""
                rows.append(row)
                row = []
                if index + 1 < characters.count && characters[index + 1] == "\n" {
                    index += 2
                } else {
                    index += 1
                }
            case "\n":
                row.append(field)
                field = ""
                rows.append(row)
                row = []
                index += 1
            default:
                field.append(character)
                index += 1
            }
        }

        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }

        return rows
    }

    // MARK: Columns

    private enum Column: Hashable {
        case roll, camera, lens, stock, iso, frame, title, note, exposure
    }

    private static func columnMap(for header: [String]) -> [Column: Int] {
        var map: [Column: Int] = [:]
        for (index, cell) in header.enumerated() {
            guard let column = column(for: cell), map[column] == nil else { continue }
            map[column] = index
        }
        return map
    }

    /// Maps a header cell the way a person would read it, ignoring case, spaces and punctuation.
    private static func column(for header: String) -> Column? {
        let key = header.lowercased().filter { $0.isLetter || $0.isNumber }
        guard !key.isEmpty else { return nil }

        switch key {
        case "roll", "rolls", "rollname", "rolllabel", "rolltitle", "rollno", "rollnumber":
            return .roll
        case "camera", "cameras", "camerabody":
            return .camera
        case "lens", "lenses":
            return .lens
        case "stock", "film", "filmstock":
            return .stock
        case "iso", "isospeed", "filmspeed", "speed":
            return .iso
        case "frame", "frames", "frameno", "framenumber", "frameindex", "number", "shot":
            return .frame
        case "title", "frametitle", "subject":
            return .title
        case "note", "notes", "framenote", "comment", "comments", "description":
            return .note
        case "exposure", "exposuredetails", "exposuresettings", "exposureline", "settings", "metering":
            return .exposure
        default:
            return nil
        }
    }

    private static func value(_ column: Column, in row: [String], mapping: [Column: Int]) -> String {
        guard let index = mapping[column], index < row.count else { return "" }
        return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Roll labels

    /// Splits "Roll 07 — Fuji streets" into its number and the title that follows it.
    private static func rollLabelParts(_ label: String) -> (number: Int?, title: String) {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        var number: Int?
        var rest = label

        if lower.hasPrefix("roll") || lower.hasPrefix("#") {
            var index = trimmed.index(
                trimmed.startIndex,
                offsetBy: lower.hasPrefix("roll") ? 4 : 1
            )

            // Skip anything between the word and the digits: "Roll # 07", "Roll 07".
            while index < trimmed.endIndex,
                  trimmed[index] == " " || trimmed[index] == "#" ||
                  trimmed[index] == "\t" || trimmed[index] == ":" || trimmed[index] == "." {
                index = trimmed.index(after: index)
            }

            var digits = ""
            while index < trimmed.endIndex, trimmed[index].isNumber {
                digits.append(trimmed[index])
                index = trimmed.index(after: index)
            }

            if !digits.isEmpty, let parsed = Int(digits), parsed > 0 {
                number = parsed
                while index < trimmed.endIndex, " -—–:·,".contains(trimmed[index]) {
                    index = trimmed.index(after: index)
                }
                rest = String(trimmed[index...])
            }
        }

        let title = rest.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = title.isEmpty ? trimmed : title
        return (number, fallback.count > 120 ? String(fallback.prefix(120)) : fallback)
    }

    private static func frameNumber(from text: String) -> Int? {
        let digits = text.filter { $0.isNumber }
        guard !digits.isEmpty, let value = Int(digits), value > 0, value < 100_000 else { return nil }
        return value
    }

    // MARK: Frames and exposure

    private static func frame(number: Int, title: String, note: String, exposure: String) -> ImportedFrame {
        let parts = exposureParts(exposure)
        return ImportedFrame(
            number: number,
            title: title,
            note: note,
            aperture: parts.aperture,
            shutterSpeed: parts.shutterSpeed,
            metering: parts.metering
        )
    }

    /// Reads "f/8 @ 1/250 · +1 for highlights" back into the editor's three fields.
    private static func exposureParts(_ text: String) -> (aperture: String, shutterSpeed: String, metering: String) {
        var remainder = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !remainder.isEmpty else { return ("", "", "") }

        var aperture = ""
        var metering = ""

        if let at = remainder.range(of: " @ ") {
            aperture = String(remainder[..<at.lowerBound]).trimmingCharacters(in: .whitespaces)
            remainder = String(remainder[at.upperBound...]).trimmingCharacters(in: .whitespaces)
        }

        if let dot = remainder.range(of: " · ") {
            let head = String(remainder[..<dot.lowerBound]).trimmingCharacters(in: .whitespaces)
            let tail = String(remainder[dot.upperBound...]).trimmingCharacters(in: .whitespaces)
            remainder = head
            metering = tail
        }

        let shutterSpeed: String
        if aperture.isEmpty {
            if remainder.lowercased().hasPrefix("f/") {
                aperture = remainder
                shutterSpeed = ""
            } else if remainder.contains("/") {
                shutterSpeed = remainder
            } else {
                shutterSpeed = ""
                metering = [remainder, metering].filter { !$0.isEmpty }.joined(separator: " · ")
            }
        } else {
            shutterSpeed = remainder
        }

        return (aperture, shutterSpeed, metering)
    }

    private static func stripBOM(_ text: String) -> String {
        text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    }
}

/// A roll being gathered while the rows are read.
private struct RollGroup {
    let label: String
    let number: Int?
    let title: String
    var camera = ""
    var lens = ""
    var filmStock = ""
    var iso = ""
    var frames: [ImportedFrame] = []
    var usedNumbers: Set<Int> = []
}

// MARK: - Import screen

struct ImportView: View {
    @ObservedObject var store: RollStore
    @Environment(\.dismiss) private var dismiss

    @State private var showingPicker = false
    @State private var preview: ImportedLog?
    @State private var problem: ImportProblem?
    @State private var outcome: ImportOutcome?

    private var stateKey: String {
        if let outcome { return "outcome-\(outcome.rollCount)-\(outcome.frameCount)" }
        if let problem { return "problem-\(problem.title)" }
        if let preview { return "preview-\(preview.fileName)" }
        return "intro"
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 14) {
                    if let outcome {
                        ImportedSummaryCard(outcome: outcome) {
                            dismiss()
                        }
                    } else if let problem {
                        ImportProblemCard(problem: problem) {
                            showingPicker = true
                        }
                    } else if let preview {
                        previewContent(preview)
                    } else {
                        ImportIntroCard {
                            showingPicker = true
                        }
                    }
                }
                .padding(16)
                .animation(.snappy(duration: 0.3), value: stateKey)
            }
        }
        .navigationTitle("Import")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showingPicker,
            allowedContentTypes: ImportReader.contentTypes,
            allowsMultipleSelection: false
        ) { result in
            handle(result)
        }
        .tint(Palette.amber)
        .preferredColorScheme(.dark)
    }

    // MARK: Preview

    @ViewBuilder
    private func previewContent(_ log: ImportedLog) -> some View {
        ImportSourceCard(log: log)

        ImportRollsCard(rolls: log.rolls)

        VStack(spacing: 10) {
            Button {
                importRolls(log)
            } label: {
                Text(log.rolls.count == 1 ? "Import 1 roll" : "Import \(log.rolls.count) rolls")
                    .font(.headline)
                    .foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Palette.amber))
            }
            .buttonStyle(.plain)

            Text("They’re added as new rolls — nothing already in your library changes.")
                .font(.caption)
                .foregroundStyle(Palette.paperMuted)
                .multilineTextAlignment(.center)

            Button {
                showingPicker = true
            } label: {
                Text("Choose another file")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.amber)
                    .padding(.top, 2)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }

    // MARK: Reading the file

    private func handle(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            read(url)
        case .failure(let error):
            // Closing the picker is not a failure worth reporting.
            guard (error as NSError).code != NSUserCancelledError else { return }
            problem = ImportProblem(
                title: "The file couldn’t be opened",
                message: "The picker closed before a file was chosen. Try again."
            )
        }
    }

    private func read(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else {
            fail(with: ImportProblem(
                title: "The file couldn’t be read",
                message: "Rollmark couldn’t open “\(url.lastPathComponent)”. Choose the file again."
            ))
            return
        }

        guard let text = ImportReader.decode(data) else {
            fail(with: ImportProblem(
                title: "That file isn’t text",
                message: "“\(url.lastPathComponent)” isn’t a CSV that can be read. Export the log as CSV and try again."
            ))
            return
        }

        do {
            let log = try ImportReader.read(
                text: text,
                fileName: url.lastPathComponent,
                existingNumbers: store.rolls.map(\.number)
            )
            withAnimation(.snappy(duration: 0.3)) {
                preview = log
                problem = nil
                outcome = nil
            }
        } catch let issue as ImportProblem {
            fail(with: issue)
        } catch {
            fail(with: ImportProblem(
                title: "The file couldn’t be read",
                message: "Something in “\(url.lastPathComponent)” didn’t look like a roll log. Choose another file."
            ))
        }
    }

    private func fail(with issue: ImportProblem) {
        withAnimation(.snappy(duration: 0.3)) {
            problem = issue
            preview = nil
            outcome = nil
        }
    }

    // MARK: Importing

    private func importRolls(_ log: ImportedLog) {
        let rolls: [Roll] = log.rolls.map { imported in
            let frames = imported.frames.map { frame in
                Frame(
                    number: frame.number,
                    title: frame.title,
                    note: frame.note,
                    shutterSpeed: frame.shutterSpeed,
                    aperture: frame.aperture,
                    metering: frame.metering
                )
            }

            return Roll(
                number: imported.number,
                title: imported.title,
                camera: imported.camera,
                lens: imported.lens,
                filmStock: imported.filmStock,
                iso: imported.iso,
                status: frames.isEmpty ? .fresh : .shot,
                frames: frames,
                capacity: max(Roll.defaultCapacity, frames.count)
            )
        }

        store.add(contentsOf: rolls)

        withAnimation(.snappy(duration: 0.3)) {
            outcome = ImportOutcome(
                rollCount: rolls.count,
                frameCount: log.totalFrames,
                skippedRows: log.skippedRows
            )
            preview = nil
            problem = nil
        }
    }
}

// MARK: - Intro

private struct ImportIntroCard: View {
    let onChoose: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Palette.amber.opacity(0.16))
                    .frame(width: 62, height: 62)
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 25, weight: .light))
                    .foregroundStyle(Palette.amber)
            }

            VStack(spacing: 7) {
                Text("Bring a log back in")
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .foregroundStyle(Palette.ink)

                Text("Choose a CSV exported from Rollmark, or any file that uses the same columns. Every roll in it is added as a new roll — nothing already in your library changes.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(action: onChoose) {
                HStack(spacing: 7) {
                    Image(systemName: "folder")
                        .font(.footnote.weight(.semibold))
                    Text("Choose CSV file")
                        .font(.headline)
                }
                .foregroundStyle(Palette.paper)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(RoundedRectangle(cornerRadius: 12).fill(Palette.amber))
            }
            .buttonStyle(.plain)

            VStack(spacing: 5) {
                Rectangle()
                    .fill(Palette.ink.opacity(0.12))
                    .frame(height: 1)

                Text("COLUMNS IT READS")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.inkSecondary.opacity(0.75))
                    .kerning(1)
                    .padding(.top, 8)

                Text(RollCSV.columns.joined(separator: " · "))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .modifier(ImportPaperCard())
    }
}

// MARK: - Source card

private struct ImportSourceCard: View {
    let log: ImportedLog

    private var skippedNote: String {
        let count = log.skippedRows.count
        return count == 1
            ? "1 row can’t be read and will be skipped."
            : "\(count) rows can’t be read and will be skipped."
    }

    var body: some View {
        FormCard(title: "Found in this file") {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Palette.ink)
                    Image(systemName: "doc.text")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.amber)
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(log.fileName)
                        .font(.system(.subheadline, design: .serif).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(2)
                    Text("Matched the Rollmark columns")
                        .font(.caption)
                        .foregroundStyle(Palette.inkSecondary)
                }

                Spacer(minLength: 0)
            }

            Rectangle()
                .fill(Palette.ink.opacity(0.12))
                .frame(height: 1)

            HStack(spacing: 0) {
                ImportStat(value: log.rolls.count, label: log.rolls.count == 1 ? "Roll" : "Rolls")
                ImportStatDivider()
                ImportStat(value: log.totalFrames, label: log.totalFrames == 1 ? "Frame" : "Frames")
                if !log.skippedRows.isEmpty {
                    ImportStatDivider()
                    ImportStat(value: log.skippedRows.count, label: "Skipped")
                }
                Spacer(minLength: 0)
            }

            if !log.skippedRows.isEmpty {
                Label(skippedNote, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(Palette.inkSecondary)
            }
        }
    }
}

private struct ImportStat: View {
    let value: Int
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.inkSecondary)
                .kerning(1)
                .lineLimit(1)
        }
    }
}

private struct ImportStatDivider: View {
    var body: some View {
        Rectangle()
            .fill(Palette.ink.opacity(0.12))
            .frame(width: 1, height: 30)
            .padding(.horizontal, 14)
    }
}

// MARK: - Rolls found

private struct ImportRollsCard: View {
    let rolls: [ImportedRoll]

    var body: some View {
        FormCard(title: rolls.count == 1 ? "Roll to add" : "Rolls to add") {
            VStack(spacing: 10) {
                ForEach(Array(rolls.indices), id: \.self) { index in
                    if index > 0 {
                        Rectangle()
                            .fill(Palette.ink.opacity(0.10))
                            .frame(height: 1)
                    }
                    ImportRollRow(roll: rolls[index])
                }
            }
        }
    }
}

private struct ImportRollRow: View {
    let roll: ImportedRoll

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Palette.ink)
                Text(String(format: "%02d", roll.number))
                    .font(.system(.footnote, design: .monospaced).weight(.bold))
                    .foregroundStyle(Palette.paper)
            }
            .frame(width: 42, height: 30)

            VStack(alignment: .leading, spacing: 3) {
                Text(roll.title)
                    .font(.system(.subheadline, design: .serif).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if !roll.detailLine.isEmpty {
                    Text(roll.detailLine)
                        .font(.caption)
                        .foregroundStyle(Palette.inkSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            Text(roll.frameCountLabel)
                .font(.system(.caption2, design: .monospaced).weight(.bold))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Palette.ink.opacity(0.07)))
                .foregroundStyle(Palette.inkSecondary)
        }
    }
}

// MARK: - Problem card

private struct ImportProblemCard: View {
    let problem: ImportProblem
    let onChoose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Palette.amber.opacity(0.16))
                        .frame(width: 38, height: 38)
                    Image(systemName: "exclamationmark.triangle")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.amber)
                }

                Text(problem.title)
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .foregroundStyle(Palette.ink)
            }

            Text(problem.message)
                .font(.subheadline)
                .foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: onChoose) {
                Text("Choose another file")
                    .font(.headline)
                    .foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Palette.amber))
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(ImportPaperCard())
    }
}

// MARK: - Imported summary

private struct ImportedSummaryCard: View {
    let outcome: ImportOutcome
    let onDone: () -> Void

    private var rollText: String {
        outcome.rollCount == 1 ? "1 roll" : "\(outcome.rollCount) rolls"
    }

    private var frameText: String {
        outcome.frameCount == 1 ? "1 frame" : "\(outcome.frameCount) frames"
    }

    private var summaryLine: String {
        outcome.frameCount == 0
            ? "\(rollText) added to your library."
            : "\(rollText) and \(frameText) added to your library."
    }

    private var skippedNote: String? {
        let count = outcome.skippedRows.count
        guard count > 0 else { return nil }

        let listed = outcome.skippedRows.prefix(4).map(String.init).joined(separator: ", ")
        let tail = count > 4 ? "…" : ""

        if count == 1 {
            return "1 row couldn’t be read and was skipped (row \(listed))."
        }
        return "\(count) rows couldn’t be read and were skipped (rows \(listed)\(tail))."
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Palette.amber.opacity(0.16))
                    .frame(width: 52, height: 52)
                Image(systemName: "checkmark")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Palette.amber)
            }

            VStack(spacing: 6) {
                Text("Imported")
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .foregroundStyle(Palette.ink)

                Text(summaryLine)
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkSecondary)
                    .multilineTextAlignment(.center)

                if let skippedNote {
                    Text(skippedNote)
                        .font(.caption)
                        .foregroundStyle(Palette.inkSecondary.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .padding(.top, 2)
                }
            }

            Button(action: onDone) {
                Text("Done")
                    .font(.headline)
                    .foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Palette.amber))
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .modifier(ImportPaperCard())
    }
}

// MARK: - Paper card

private struct ImportPaperCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Palette.paper)
                    .shadow(color: Palette.shadow.opacity(0.5), radius: 6, y: 3)
            )
    }
}
