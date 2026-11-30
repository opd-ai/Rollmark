import SwiftUI
import UIKit

// MARK: - What to show

/// What the full-screen viewer was opened on: the frame as it reads at that moment, and which of
/// its photos to show first.
struct FramePhotoViewerTarget: Identifiable {
    let id = UUID()
    let frame: Frame
    let startIndex: Int
}

// MARK: - Viewer

/// A frame's photos edge to edge on the dark background, with the frame's caption underneath:
/// its number, title, exposure line and note, and how far through the photos the swipe has got.
/// Swipe to move between the photos, tap or drag down to close, and share the photo on screen.
struct FrameViewerView: View {
    @Environment(\.dismiss) private var dismiss

    let frame: Frame

    @State private var index: Int
    /// How far the viewer has been pulled down, 0 while it rests.
    @State private var dragTranslation: CGFloat = 0
    @State private var sharedFile: ExportedFile?

    /// The viewer reads a photo at the size it covers the screen; the stored copy is at most 1800px.
    private static let viewerPixel: CGFloat = 1800
    /// How far the drag has to travel before letting go closes the viewer.
    private static let closeThreshold: CGFloat = 110

    init(frame: Frame, startIndex: Int) {
        self.frame = frame
        let last = max(frame.photoIDs.count - 1, 0)
        _index = State(initialValue: min(max(startIndex, 0), last))
    }

    private var photoNames: [String] { frame.photoIDs }

    private var currentPhotoName: String? {
        photoNames.indices.contains(index) ? photoNames[index] : nil
    }

    private var numberText: String {
        String(format: "%02d", frame.number)
    }

    /// The frame's title, or "Frame 07" for a frame that was never titled.
    private var displayTitle: String {
        let trimmed = frame.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Frame \(numberText)" : frame.title
    }

    private var noteText: String {
        frame.note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The header steps back as the viewer is pulled away.
    private var topBarOpacity: Double {
        1 - Double(min(max(dragTranslation / 220, 0), 1))
    }

    var body: some View {
        ZStack(alignment: .top) {
            Palette.background
                .ignoresSafeArea()

            VStack(spacing: 0) {
                pager
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(edges: .top)
                    .contentShape(Rectangle())
                    .onTapGesture { close() }
                    .accessibilityAction(.default) { close() }

                captionPanel
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
                    .contentShape(RoundedRectangle(cornerRadius: 20))
                    .onTapGesture { close() }
            }
            .offset(y: dragTranslation)
            .simultaneousGesture(dismissDrag)

            topBar
                .opacity(topBarOpacity)
        }
        .preferredColorScheme(.dark)
        .sheet(item: $sharedFile) { file in
            ShareSheet(items: [file.url])
        }
    }

    // MARK: Photos

    private var pager: some View {
        Group {
            if photoNames.isEmpty {
                Text("No photos for this frame")
                    .font(.system(.subheadline, design: .serif))
                    .foregroundStyle(Palette.paperMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                TabView(selection: $index) {
                    ForEach(Array(photoNames.enumerated()), id: \.offset) { offset, name in
                        FrameViewerPhoto(name: name, maxPixel: Self.viewerPixel)
                            .tag(offset)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
        }
    }

    // MARK: Header

    private var topBar: some View {
        HStack(spacing: 12) {
            roundButton(systemName: "chevron.down", label: "Close the viewer") {
                close()
            }

            Spacer(minLength: 8)

            Text("FRAME \(numberText)")
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .kerning(1.8)
                .foregroundStyle(Palette.amber)
                .shadow(color: Palette.shadow.opacity(0.6), radius: 4, y: 1)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            roundButton(systemName: "square.and.arrow.up", label: "Share this photo") {
                shareCurrent()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    /// One of the two round buttons that float over the photo, in the app's paper style.
    private func roundButton(
        systemName: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Palette.paper.opacity(0.92)))
                .overlay(Circle().strokeBorder(Palette.paper, lineWidth: 0.5))
                .shadow(color: Palette.shadow.opacity(0.45), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Caption

    private var captionPanel: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(displayTitle)
                    .font(.system(.title2, design: .serif).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                if photoNames.count > 1 {
                    Text("\(index + 1) of \(photoNames.count)")
                        .font(.system(.caption, design: .monospaced).weight(.bold))
                        .foregroundStyle(Palette.amber)
                        .kerning(1)
                        .contentTransition(.numericText())
                        .accessibilityLabel("Photo \(index + 1) of \(photoNames.count)")
                }
            }

            if let exposureLine = frame.exposureLine {
                Text(exposureLine)
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(Palette.amber)
                    .kerning(0.5)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !noteText.isEmpty {
                Text(noteText)
                    .font(.subheadline)
                    .foregroundStyle(Palette.inkSecondary)
                    .lineSpacing(3)
                    .lineLimit(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.55), radius: 10, y: 4)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(captionAccessibilityLabel)
    }

    private var captionAccessibilityLabel: String {
        var parts = ["Frame \(numberText)", displayTitle]
        if let exposureLine = frame.exposureLine { parts.append(exposureLine) }
        if !noteText.isEmpty { parts.append(noteText) }
        if photoNames.count > 1 { parts.append("Photo \(index + 1) of \(photoNames.count)") }
        return parts.joined(separator: ". ")
    }

    // MARK: Actions

    /// Hands the photo on screen to the system share sheet.
    private func shareCurrent() {
        guard let name = currentPhotoName else { return }
        sharedFile = ExportedFile(url: FramePhotoStore.url(for: name))
    }

    private func close() {
        dismiss()
    }

    // MARK: Drag to close

    private var dismissDrag: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard isVertical(value.translation) else { return }
                dragTranslation = max(value.translation.height, 0)
            }
            .onEnded { value in
                guard isVertical(value.translation) else { return }

                let pulledFar = value.translation.height > Self.closeThreshold
                let flickedDown = value.predictedEndTranslation.height > 240

                if pulledFar || flickedDown {
                    close()
                } else {
                    withAnimation(.snappy(duration: 0.3)) {
                        dragTranslation = 0
                    }
                }
            }
    }

    /// A pull that is more down than sideways, so the photo pager keeps its swipes.
    private func isVertical(_ translation: CGSize) -> Bool {
        abs(translation.height) > abs(translation.width)
    }
}

// MARK: - Full screen photo

/// One stored photo, read at the size the viewer shows it, fitted to the dark background.
private struct FrameViewerPhoto: View {
    let name: String
    var maxPixel: CGFloat = 1800

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.clear

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                ProgressView()
                    .tint(Palette.paperMuted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: name) {
            image = await FramePhotoStore.image(named: name, maxPixel: maxPixel)
        }
    }
}
