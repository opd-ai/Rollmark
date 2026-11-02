import SwiftUI

// MARK: - Palette

enum Palette {
    static let background = Color(red: 0.12, green: 0.10, blue: 0.08)
    static let paper = Color(red: 0.96, green: 0.93, blue: 0.88)
    static let paperMuted = Color(red: 0.90, green: 0.86, blue: 0.79)
    static let ink = Color(red: 0.17, green: 0.14, blue: 0.11)
    static let inkSecondary = Color(red: 0.45, green: 0.40, blue: 0.34)
    static let amber = Color(red: 0.83, green: 0.54, blue: 0.11)
    static let shadow = Color(red: 0.05, green: 0.04, blue: 0.02)
}

// MARK: - Development status

enum DevelopmentStatus: String, Codable, CaseIterable, Identifiable {
    case fresh = "Fresh"
    case shot = "Shot"
    case developing = "In the tank"
    case scanned = "Scanned"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .fresh: return Color(red: 0.47, green: 0.44, blue: 0.40)
        case .shot: return Palette.amber
        case .developing: return Color(red: 0.30, green: 0.46, blue: 0.58)
        case .scanned: return Color(red: 0.38, green: 0.54, blue: 0.28)
        }
    }
}

// MARK: - Models

struct Frame: Identifiable, Encodable, Hashable {
    var id: UUID = UUID()
    var number: Int
    var title: String
    var note: String = ""
    var shutterSpeed: String = ""
    var aperture: String = ""
    var metering: String = ""
    var createdAt: Date = Date()
}

extension Frame: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, number, title, note, shutterSpeed, aperture, metering, createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        number = try container.decode(Int.self, forKey: .number)
        title = try container.decode(String.self, forKey: .title)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        shutterSpeed = try container.decodeIfPresent(String.self, forKey: .shutterSpeed) ?? ""
        aperture = try container.decodeIfPresent(String.self, forKey: .aperture) ?? ""
        metering = try container.decodeIfPresent(String.self, forKey: .metering) ?? ""
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}

struct Roll: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var number: Int = 1
    var title: String
    var camera: String = ""
    var lens: String = ""
    var filmStock: String = ""
    var iso: String = ""
    var status: DevelopmentStatus = .fresh
    var createdAt: Date = Date()
    var frames: [Frame] = []

    /// Lower sorts earlier: rolls still moving through the pipeline first.
    var progressOrder: Int {
        switch status {
        case .shot: return 0
        case .developing: return 1
        case .fresh: return 2
        case .scanned: return 3
        }
    }

    var isInProgress: Bool {
        status == .shot || status == .developing
    }
}

// MARK: - Status chip

struct StatusChip: View {
    let status: DevelopmentStatus

    var body: some View {
        Text(status.rawValue)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(status.color.opacity(0.18)))
            .overlay(Capsule().strokeBorder(status.color.opacity(0.45), lineWidth: 1))
            .foregroundStyle(status.color)
    }
}

// MARK: - Film frame badge

struct FrameBadge: View {
    let number: Int

    var body: some View {
        VStack(spacing: 3) {
            sprockets
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Palette.ink)
                Text(String(format: "%02d", number))
                    .font(.system(.footnote, design: .monospaced).weight(.bold))
                    .foregroundStyle(Palette.paper)
            }
            .frame(width: 46, height: 34)
            sprockets
        }
    }

    private var sprockets: some View {
        HStack(spacing: 5) {
            ForEach(0..<4, id: \.self) { _ in
                Circle()
                    .frame(width: 3.5, height: 3.5)
                    .foregroundStyle(Palette.ink.opacity(0.3))
            }
        }
    }
}