import SwiftUI
import UIKit

/// Renders a roll as a print-formatted contact sheet and hands it to the system print dialog.
enum ContactSheetPrint {
    static func present(for roll: Roll) {
        let formatter = UIMarkupTextPrintFormatter(markupText: markup(for: roll))
        formatter.perPageContentInsets = UIEdgeInsets(top: 28, left: 28, bottom: 28, right: 28)

        let info = UIPrintInfo.printInfo()
        info.jobName = "Rollmark \(String(format: "%02d", roll.number))"
        info.outputType = .general
        info.duplex = .none

        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printFormatter = formatter
        controller.present(animated: true, completionHandler: nil)
    }

    static func markup(for roll: Roll) -> String {
        let frames = roll.frames.sorted { $0.number < $1.number }
        let cameraLine = [roll.camera, roll.lens].filter { !$0.isEmpty }.joined(separator: " · ")

        var filmParts: [String] = []
        if !roll.filmStock.isEmpty { filmParts.append(roll.filmStock) }
        if !roll.iso.isEmpty { filmParts.append("ISO \(roll.iso)") }
        let filmLine = filmParts.joined(separator: " · ")

        let frameCount: String
        switch frames.count {
        case 0: frameCount = "No frames logged"
        case 1: frameCount = "1 frame"
        default: frameCount = "\(frames.count) frames"
        }

        let stamp = Date().formatted(date: .abbreviated, time: .shortened)

        var html: [String] = []
        html.append("<!DOCTYPE html><html><head><meta charset=\"utf-8\"><style>")
        html.append(style)
        html.append("</style></head><body>")

        html.append("<div class=\"head\">")
        html.append("<div class=\"rollno\">ROLL \(String(format: "%02d", roll.number))</div>")
        html.append("<h1>\(escape(roll.title.isEmpty ? "Untitled roll" : roll.title))</h1>")
        if !cameraLine.isEmpty {
            html.append("<div class=\"meta\">\(escape(cameraLine))</div>")
        }
        if !filmLine.isEmpty {
            html.append("<div class=\"meta\">\(escape(filmLine))</div>")
        }
        html.append("<div class=\"meta\">\(escape(roll.status.rawValue)) · \(frameCount)</div>")
        html.append("</div>")

        if frames.isEmpty {
            html.append("<p class=\"quiet\">No frames have been logged for this roll yet.</p>")
        } else {
            html.append("<table class=\"grid\">")
            var index = 0
            while index < frames.count {
                html.append("<tr>")
                for _ in 0..<3 {
                    if index < frames.count {
                        html.append(cell(for: frames[index]))
                    } else {
                        html.append("<td class=\"empty\"></td>")
                    }
                    index += 1
                }
                html.append("</tr>")
            }
            html.append("</table>")
        }

        html.append("<div class=\"foot\">Rollmark · contact sheet printed \(escape(stamp))</div>")
        html.append("</body></html>")

        return html.joined(separator: "\n")
    }

    // MARK: - Pieces

    private static func cell(for frame: Frame) -> String {
        let number = String(format: "%02d", frame.number)
        let trimmedTitle = frame.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmedTitle.isEmpty ? "Frame \(number)" : trimmedTitle

        var parts: [String] = ["<td>"]
        parts.append("<div class=\"badge\">\(number)</div>")
        parts.append("<div class=\"ftitle\">\(escape(title))</div>")
        if let exposure = frame.exposureLine {
            parts.append("<div class=\"fexp\">\(escape(exposure))</div>")
        }
        let note = frame.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty {
            let body = escape(note).replacingOccurrences(of: "\n", with: "<br>")
            parts.append("<div class=\"fnote\">\(body)</div>")
        }
        parts.append("</td>")
        return parts.joined()
    }

    private static func escape(_ value: String) -> String {
        var out = value
        out = out.replacingOccurrences(of: "&", with: "&amp;")
        out = out.replacingOccurrences(of: "<", with: "&lt;")
        out = out.replacingOccurrences(of: ">", with: "&gt;")
        out = out.replacingOccurrences(of: "\"", with: "&quot;")
        return out
    }

    private static let style = """
    body { font-family: Georgia, "Times New Roman", serif; color: #2b241c; margin: 0; padding: 0; }
    .head { border-bottom: 2px solid #d48a1c; padding-bottom: 9px; margin-bottom: 13px; }
    .rollno { font-family: "Courier New", monospace; font-size: 9.5pt; font-weight: bold; letter-spacing: 2px; color: #b06f12; }
    h1 { font-size: 19pt; font-weight: 600; margin: 4px 0 6px 0; line-height: 1.15; }
    .meta { font-family: "Courier New", monospace; font-size: 8.5pt; color: #6b6055; margin-top: 1px; }
    table.grid { width: 100%; border-collapse: collapse; }
    table.grid tr { page-break-inside: avoid; }
    table.grid td { width: 33.3%; vertical-align: top; padding: 7px; border: 1px solid #cfc6b8; }
    table.grid td.empty { border: 1px solid #cfc6b8; }
    .badge { font-family: "Courier New", monospace; font-size: 8pt; font-weight: bold; letter-spacing: 1px; color: #f6eedf; background-color: #2b241c; padding: 2px 6px; display: inline-block; margin-bottom: 5px; }
    .ftitle { font-size: 10pt; font-weight: 600; line-height: 1.2; margin-bottom: 3px; }
    .fexp { font-family: "Courier New", monospace; font-size: 7.8pt; color: #b06f12; margin-bottom: 3px; }
    .fnote { font-size: 8pt; color: #4a4139; line-height: 1.35; }
    .quiet { font-size: 9pt; font-style: italic; color: #8a7f72; }
    .foot { margin-top: 14px; border-top: 1px solid #cfc6b8; padding-top: 6px; font-family: "Courier New", monospace; font-size: 7.5pt; letter-spacing: 1px; color: #8a7f72; }
    """
}
