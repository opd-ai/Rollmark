import ImageIO
import SwiftUI
import UIKit

// MARK: - Storage

/// Keeps a frame's photos in the app's own storage, so they stay put however the Photos library changes.
enum FramePhotoStore {
    private static let folderName = "FramePhotos"

    /// Longest edge of the copy kept on disk.
    private static let storedPixel: CGFloat = 1800

    private static let cache = NSCache<NSString, UIImage>()

    static var directory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let folder = base.appendingPathComponent(folderName, isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder
    }

    static func url(for name: String) -> URL {
        directory.appendingPathComponent(name)
    }

    /// Copies picked image data into the app's storage and returns the stored file's name.
    static func store(data: Data) -> String? {
        guard let image = downsampled(data: data, maxPixel: storedPixel),
              let jpeg = image.jpegData(compressionQuality: 0.85) else { return nil }

        let name = UUID().uuidString + ".jpg"
        do {
            try jpeg.write(to: url(for: name), options: .atomic)
            return name
        } catch {
            return nil
        }
    }

    static func delete(names: [String]) {
        for name in names where !name.isEmpty {
            try? FileManager.default.removeItem(at: url(for: name))
        }
    }

    /// A photo for display, downsampled to `maxPixel` and kept in memory for reuse.
    static func image(named name: String, maxPixel: CGFloat) async -> UIImage? {
        let key = "\(name)@\(Int(maxPixel))" as NSString
        if let hit = cache.object(forKey: key) { return hit }

        let fileURL = url(for: name)
        let loaded = await Task.detached(priority: .userInitiated) { () async -> UIImage? in
            guard let data = try? Data(contentsOf: fileURL) else { return nil }
            return downsampled(data: data, maxPixel: maxPixel)
        }.value

        if let loaded { cache.setObject(loaded, forKey: key) }
        return loaded
    }

    // MARK: Decoding

    private static func downsampled(data: Data, maxPixel: CGFloat) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }

        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}

// MARK: - Photo tile

/// One stored photo, read from the app's own storage and filled into whatever frame it is given.
struct FramePhotoImage: View {
    let name: String
    var maxPixel: CGFloat = 260

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Palette.paperMuted

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .font(.caption)
                    .foregroundStyle(Palette.inkSecondary.opacity(0.5))
            }
        }
        .clipped()
        .task(id: name) {
            guard image == nil else { return }
            image = await FramePhotoStore.image(named: name, maxPixel: maxPixel)
        }
    }
}

// MARK: - Timeline strip

/// The small square thumbnails a frame shows inside its row on the contact-sheet timeline.
/// Tapping one reports its place in the frame, so it can open full screen.
struct FramePhotoStrip: View {
    let names: [String]
    var onOpenPhoto: ((Int) -> Void)? = nil

    private static let limit = 4
    private static let side: CGFloat = 32

    private var shown: [String] { Array(names.prefix(Self.limit)) }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(shown.enumerated()), id: \.element) { offset, name in
                thumbnail(name: name, offset: offset)
            }

            if names.count > shown.count {
                Text("+\(names.count - shown.count)")
                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(width: Self.side, height: Self.side)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Palette.paperMuted))
                    .accessibilityHidden(true)
            }
        }
        .padding(.top, 3)
    }

    private func thumbnail(name: String, offset: Int) -> some View {
        FramePhotoImage(name: name, maxPixel: 140)
            .frame(width: Self.side, height: Self.side)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(Palette.ink.opacity(0.18), lineWidth: 0.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: 5))
            .onTapGesture { onOpenPhoto?(offset) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Photo \(offset + 1) of \(names.count)")
            .accessibilityAddTraits(onOpenPhoto == nil ? AccessibilityTraits() : .isButton)
            .accessibilityHint(onOpenPhoto == nil ? "" : "Opens it full screen")
    }
}
