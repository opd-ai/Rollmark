import PhotosUI
import SwiftUI
import UIKit

struct RollDetailView: View {
    @ObservedObject var store: RollStore
    @ObservedObject var gear: GearStore
    @ObservedObject var settings: SettingsStore
    @ObservedObject var recipes: RecipeStore
    let rollID: UUID

    @State private var frameBeingEdited: Frame?
    /// The frame whose photos the full-screen viewer is showing, opened on one of them.
    @State private var photoViewer: FramePhotoViewerTarget?
    @State private var showingNewFrame = false
    @State private var showingEditRoll = false
    @State private var showingDevelopTimer = false
    @State private var showingRecipes = false
    @State private var showingReminder = false
    @State private var exportedFile: ExportedFile?
    @State private var exportFailure: ExportFailure?

    /// What is typed in the quick capture bar, waiting for the shutter.
    @State private var captureTitle = ""
    /// The short "Frame 07 saved" confirmation, cleared on its own.
    @State private var captureConfirmation: FrameConfirmation?
    /// The short "Roll 7 added" confirmation after a duplicate, cleared on its own.
    @State private var duplicateConfirmation: RollConfirmation?
    /// What is typed in the frame search, filtering the timeline as it changes.
    @State private var frameQuery = ""
    /// Whether the log is in selection mode, and which frames are checkmarked while it is.
    @State private var isSelectingFrames = false
    @State private var selectedFrameIDs: Set<UUID> = []
    /// The confirmation that removes every checkmarked frame at once.
    @State private var isConfirmingSelectedDelete = false

    /// Whether the roll is read as a contact sheet grid, or as the row timeline. Remembered across launches.
    @AppStorage("rollmark.rollLogIsGrid") private var logViewIsGrid = false

    private var roll: Roll? {
        store.rolls.first { $0.id == rollID }
    }

    private var sortedFrames: [Frame] {
        (roll?.frames ?? []).sorted { $0.number < $1.number }
    }

    /// The search text without surrounding spaces, so a field of spaces is not a search.
    private var trimmedFrameQuery: String {
        frameQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isFrameSearching: Bool {
        !trimmedFrameQuery.isEmpty
    }

    /// The frames the log shows: the whole roll, or only the ones the search matches.
    private var visibleFrames: [Frame] {
        guard isFrameSearching else { return sortedFrames }
        return sortedFrames.filter { $0.matches(trimmedFrameQuery) }
    }

    /// The one short message the log is showing: the frame just saved, or the roll just duplicated.
    private var confirmationText: String? {
        captureConfirmation?.text ?? duplicateConfirmation?.text
    }

    /// The frames the selection holds, in the roll's own order.
    private var selectedFrames: [Frame] {
        sortedFrames.filter { selectedFrameIDs.contains($0.id) }
    }

    /// "3 frames selected" — how many the bar at the bottom is acting on.
    private var selectionCountLine: String {
        let count = selectedFrames.count
        return count == 1 ? "1 frame selected" : "\(count) frames selected"
    }

    /// "Delete 3 frames?" — or "Delete this frame?" for a single one.
    private var selectedDeleteTitle: String {
        let count = selectedFrames.count
        return count == 1 ? "Delete this frame?" : "Delete \(count) frames?"
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            if let roll {
                if logViewIsGrid {
                    contactSheet(for: roll)
                } else {
                    frameTimeline(for: roll)
                }
            } else {
                Text("Roll not found")
                    .foregroundStyle(Palette.paperMuted)
            }
        }
        .overlay(alignment: .bottom) {
            if let confirmationText {
                CaptureConfirmationPill(text: confirmationText)
                    .padding(.horizontal, 16)
                    .padding(.bottom, isSelectingFrames ? 156 : 84)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .navigationTitle(roll.map { "\($0.number) — \($0.title)" } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if isSelectingFrames {
                    Button("Cancel") { endSelection() }
                        .fontWeight(.semibold)
                        .accessibilityHint("Leaves the log and its frames exactly as they were")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.snappy(duration: 0.3)) {
                        logViewIsGrid.toggle()
                    }
                } label: {
                    Image(systemName: logViewIsGrid ? "list.bullet" : "square.grid.2x2")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel(logViewIsGrid ? "Read the roll as a list" : "Read the roll as a contact sheet")
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let roll {
                    Menu {
                        if !isSelectingFrames {
                            Button {
                                beginSelection()
                            } label: {
                                Label("Select frames", systemImage: "checkmark.circle")
                            }
                            .disabled(sortedFrames.isEmpty)

                            Divider()
                        }

                        Button {
                            showingDevelopTimer = true
                        } label: {
                            Label("Develop timer", systemImage: "timer")
                        }

                        Button {
                            showingRecipes = true
                        } label: {
                            Label("Recipes", systemImage: "book")
                        }

                        Button {
                            showingReminder = true
                        } label: {
                            Label("Remind me to develop", systemImage: "bell.badge")
                        }

                        Button {
                            duplicateRoll(roll)
                        } label: {
                            Label("Duplicate roll", systemImage: "doc.on.doc")
                        }

                        Divider()

                        Button {
                            exportRoll(roll)
                        } label: {
                            Label("Export as CSV", systemImage: "square.and.arrow.up")
                        }

                        Button {
                            shareContactSheet(roll)
                        } label: {
                            Label("Share contact sheet image", systemImage: "photo.on.rectangle")
                        }

                        Button {
                            ContactSheetPrint.present(for: roll)
                        } label: {
                            Label("Print contact sheet", systemImage: "printer")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .fontWeight(.semibold)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingNewFrame = true
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let roll {
                VStack(spacing: 0) {
                    QuickCaptureBar(
                        frameNumber: store.nextFrameNumber(for: roll.id),
                        title: $captureTitle
                    ) {
                        captureFrame(in: roll)
                    }

                    if isSelectingFrames {
                        FrameSelectionBar(
                            countLine: selectionCountLine,
                            isEnabled: !selectedFrameIDs.isEmpty,
                            onStar: { setPickOnSelectedFrames(true) },
                            onUnstar: { setPickOnSelectedFrames(false) },
                            onDelete: { isConfirmingSelectedDelete = true }
                        )
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.snappy(duration: 0.3), value: isSelectingFrames)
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
        .fullScreenCover(item: $photoViewer) { target in
            FrameViewerView(frame: target.frame, startIndex: target.startIndex)
        }
        .sheet(isPresented: $showingEditRoll) {
            if let roll {
                RollFormView(store: store, gear: gear, settings: settings, roll: roll)
            }
        }
        .sheet(isPresented: $showingDevelopTimer) {
            DevelopTimerView(store: store, recipes: recipes, rollID: rollID)
        }
        .sheet(isPresented: $showingRecipes) {
            RecipesSheet(recipes: recipes)
        }
        .sheet(isPresented: $showingReminder) {
            if let roll {
                RollReminderSheet(store: store, roll: roll)
            }
        }
        .sheet(item: $exportedFile) { file in
            ShareSheet(items: [file.url])
        }
        .alert(
            exportFailure?.title ?? "",
            isPresented: Binding(
                get: { exportFailure != nil },
                set: { newValue in
                    if !newValue { exportFailure = nil }
                }
            ),
            presenting: exportFailure
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { failure in
            Text(failure.message)
        }
        .alert(selectedDeleteTitle, isPresented: $isConfirmingSelectedDelete) {
            Button("Delete", role: .destructive) { deleteSelectedFrames() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The selected frames and their photos are removed from this roll. This can’t be undone.")
        }
        .preferredColorScheme(.dark)
        .animation(.snappy(duration: 0.3), value: captureConfirmation)
        .animation(.snappy(duration: 0.3), value: duplicateConfirmation)
        .task { clearDeliveredReminder() }
        .onDisappear {
            frameQuery = ""
            endSelection()
        }
    }

    // MARK: Frame timeline

    /// The roll read as the row-per-frame timeline: the header card, the frame search, then every
    /// exposure in order — or only the frames the search matches.
    private func frameTimeline(for roll: Roll) -> some View {
        List {
            Section {
                RollHeaderCard(roll: roll, onCancelReminder: {
                    cancelReminder(for: roll)
                }) {
                    showingEditRoll = true
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
            }

            Section {
                FrameSearchField(
                    text: $frameQuery,
                    matchCount: visibleFrames.count,
                    totalCount: sortedFrames.count
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 10, trailing: 16))
                .listRowSeparator(.hidden)
            }

            Section {
                if sortedFrames.isEmpty {
                    emptyFramesNotice(for: roll)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                } else if visibleFrames.isEmpty {
                    NoMatchingFramesNotice(query: trimmedFrameQuery) {
                        clearFrameSearch()
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(visibleFrames) { frame in
                        timelineRow(for: frame, in: roll)
                    }
                }
            } header: {
                framesSectionHeader
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .animation(.snappy(duration: 0.35), value: visibleFrames)
    }

    /// One frame on the timeline: its row with the swipe actions that star or delete it — and, while
    /// frames are being selected, a tap that checks it for a batch action instead of opening it.
    @ViewBuilder
    private func timelineRow(for frame: Frame, in roll: Roll) -> some View {
        let isSelected = selectedFrameIDs.contains(frame.id)

        let row = FrameRow(
            frame: frame,
            isLast: frame.id == visibleFrames.last?.id,
            isSelecting: isSelectingFrames,
            isSelected: isSelected,
            onOpenPhoto: { offset in
                photoViewer = FramePhotoViewerTarget(frame: frame, startIndex: offset)
            }
        )
        .listRowBackground(
            RoundedRectangle(cornerRadius: 12)
                .fill(Palette.paper)
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Palette.amber, lineWidth: isSelected ? 2 : 0)
                }
        )
        .listRowSeparator(.hidden)
        .contentShape(Rectangle())
        .onTapGesture {
            if isSelectingFrames {
                toggleSelection(of: frame.id)
            } else {
                frameBeingEdited = frame
            }
        }
        .accessibilityHint(
            isSelectingFrames
                ? (isSelected ? "Removes its checkmark" : "Checks the frame for a batch action")
                : "Opens the frame editor"
        )

        if isSelectingFrames {
            row
        } else {
            row
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        withAnimation(.snappy(duration: 0.35)) {
                            store.deleteFrame(frame.id, in: roll.id)
                        }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button {
                        withAnimation(.snappy(duration: 0.3)) {
                            store.togglePick(forFrame: frame.id, in: roll.id)
                        }
                    } label: {
                        Label(
                            frame.isPick ? "Unstar" : "Star",
                            systemImage: frame.isPick ? "star.slash" : "star"
                        )
                    }
                    .tint(Palette.amber)
                }
        }
    }

    /// The quiet "Frames" label, carrying the match count while a search is active.
    private var framesSectionHeader: some View {
        HStack(spacing: 8) {
            Text(isFrameSearching ? "Matching frames" : "Frames")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Palette.paperMuted)
                .kerning(1)

            if isFrameSearching {
                Text("\(visibleFrames.count) of \(sortedFrames.count)")
                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                    .foregroundStyle(Palette.amber)
                    .contentTransition(.numericText())
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: Contact sheet grid

    /// The roll read as a contact sheet: three columns of numbered frame squares, each showing the
    /// frame's first photo, or a typographic card with its number and title when it has none.
    private func contactSheet(for roll: Roll) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                RollHeaderCard(roll: roll, onCancelReminder: {
                    cancelReminder(for: roll)
                }) {
                    showingEditRoll = true
                }

                FrameSearchField(
                    text: $frameQuery,
                    matchCount: visibleFrames.count,
                    totalCount: sortedFrames.count
                )

                if sortedFrames.isEmpty {
                    emptyFramesNotice(for: roll)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Palette.paper)
                        )
                } else if visibleFrames.isEmpty {
                    NoMatchingFramesNotice(query: trimmedFrameQuery) {
                        clearFrameSearch()
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Palette.paper)
                    )
                } else {
                    LazyVGrid(columns: contactSheetColumns, spacing: 12) {
                        ForEach(visibleFrames) { frame in
                            contactSheetTile(for: frame)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .animation(.snappy(duration: 0.35), value: visibleFrames)
    }

    private var contactSheetColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)
    }

    private func contactSheetLabel(for frame: Frame) -> String {
        let number = String(format: "%02d", frame.number)
        var label = frame.title.isEmpty ? "Frame \(number)" : "Frame \(number), \(frame.title)"
        if frame.isPick { label += ", a pick" }
        return label
    }

    /// One frame on the contact sheet. A tap opens its editor — or, while frames are being selected,
    /// checks it for a batch action.
    private func contactSheetTile(for frame: Frame) -> some View {
        let isSelected = selectedFrameIDs.contains(frame.id)

        return Button {
            if isSelectingFrames {
                toggleSelection(of: frame.id)
            } else {
                frameBeingEdited = frame
            }
        } label: {
            FrameContactSheetTile(frame: frame)
                .overlay(alignment: .bottomTrailing) {
                    if isSelectingFrames {
                        SelectionCheckmark(isSelected: isSelected)
                            .padding(6)
                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Palette.amber, lineWidth: isSelected ? 3 : 0)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(contactSheetLabel(for: frame))
        .accessibilityHint(
            isSelectingFrames
                ? (isSelected ? "Removes its checkmark" : "Checks the frame for a batch action")
                : "Opens the frame editor"
        )
    }

    /// Drops the frame search, bringing the whole roll back.
    private func clearFrameSearch() {
        withAnimation(.snappy(duration: 0.25)) {
            frameQuery = ""
        }
    }

    // MARK: Selection

    /// Puts the log into selection mode with nothing checkmarked yet.
    private func beginSelection() {
        withAnimation(.snappy(duration: 0.3)) {
            selectedFrameIDs.removeAll()
            isSelectingFrames = true
        }
    }

    /// Leaves selection mode, dropping the checkmarks and keeping every frame exactly as it was.
    private func endSelection() {
        withAnimation(.snappy(duration: 0.3)) {
            isSelectingFrames = false
            selectedFrameIDs.removeAll()
        }
    }

    private func toggleSelection(of frameID: UUID) {
        withAnimation(.snappy(duration: 0.2)) {
            if selectedFrameIDs.contains(frameID) {
                selectedFrameIDs.remove(frameID)
            } else {
                selectedFrameIDs.insert(frameID)
            }
        }
    }

    /// Stars or un-stars every checkmarked frame at once.
    private func setPickOnSelectedFrames(_ isPick: Bool) {
        guard let roll, !selectedFrameIDs.isEmpty else { return }
        withAnimation(.snappy(duration: 0.3)) {
            store.setPick(isPick, forFrames: selectedFrameIDs, in: roll.id)
        }
    }

    /// Removes every checkmarked frame, and the photos hanging on them, in one go.
    private func deleteSelectedFrames() {
        guard let roll, !selectedFrameIDs.isEmpty else { return }
        let ids = selectedFrameIDs

        withAnimation(.snappy(duration: 0.35)) {
            store.deleteFrames(ids, in: roll.id)
            isSelectingFrames = false
            selectedFrameIDs.removeAll()
        }
    }

    /// The quiet invitation shown on a roll with nothing logged yet, in either view.
    private func emptyFramesNotice(for roll: Roll) -> some View {
        VStack(spacing: 8) {
            Text("No frames logged yet")
                .font(.system(.headline, design: .serif))
                .foregroundStyle(Palette.ink)
            Text("Type a title in the bar below and tap the shutter to log frame \(String(format: "%02d", store.nextFrameNumber(for: roll.id))).")
                .font(.caption)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .foregroundStyle(Palette.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    // MARK: Quick capture

    /// Logs the frame the bar is showing from the typed title alone, then names it in a short confirmation.
    private func captureFrame(in roll: Roll) {
        let trimmed = captureTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = store.nextFrameNumber(for: roll.id)
        let frame = Frame(number: number, title: trimmed)

        withAnimation(.snappy(duration: 0.35)) {
            store.addFrame(frame, to: roll.id)
            captureTitle = ""
        }

        if settings.shutterHapticsEnabled {
            QuickCaptureFeedback.shutter()
        }

        if settings.savedConfirmationEnabled {
            showCaptureConfirmation(FrameConfirmation(number: number, title: trimmed))
        }
    }

    private func showCaptureConfirmation(_ confirmation: FrameConfirmation) {
        withAnimation(.snappy(duration: 0.3)) {
            duplicateConfirmation = nil
            captureConfirmation = confirmation
        }

        let shown = confirmation.id
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard captureConfirmation?.id == shown else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                captureConfirmation = nil
            }
        }
    }

    /// Adds a copy of the roll to the library and names its number so the copy is easy to find.
    private func duplicateRoll(_ roll: Roll) {
        let copy = store.duplicate(roll)
        let confirmation = RollConfirmation(number: copy.number)

        withAnimation(.snappy(duration: 0.3)) {
            captureConfirmation = nil
            duplicateConfirmation = confirmation
        }

        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard duplicateConfirmation?.id == confirmation.id else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                duplicateConfirmation = nil
            }
        }
    }

    private func exportRoll(_ roll: Roll) {
        guard let url = RollCSV.rollFile(roll) else {
            exportFailure = .csv
            return
        }
        exportedFile = ExportedFile(url: url)
    }

    private func shareContactSheet(_ roll: Roll) {
        guard let url = ContactSheetImage.file(for: roll) else {
            exportFailure = .contactSheet
            return
        }
        exportedFile = ExportedFile(url: url)
    }

    // MARK: Reminder

    /// Drops the roll's reminder and the notification waiting behind it.
    private func cancelReminder(for roll: Roll) {
        RollReminders.cancel(for: roll.id)
        guard var updated = store.rolls.first(where: { $0.id == roll.id }) else { return }
        updated.reminderDate = nil
        withAnimation(.snappy(duration: 0.3)) {
            store.update(updated)
        }
    }

    /// A reminder that has already fired is no longer pending, so the card stops showing it.
    private func clearDeliveredReminder() {
        guard let roll, let date = roll.reminderDate, date <= Date() else { return }
        cancelReminder(for: roll)
    }
}

// MARK: - Quick capture

/// The frame the shutter just saved, enough to confirm what was logged.
private struct FrameConfirmation: Identifiable, Equatable {
    let id = UUID()
    let number: Int
    let title: String

    /// `Frame 07 saved`, or “Frame 07 “Golden hour” saved” when the frame has a title.
    var text: String {
        let frame = "Frame \(String(format: "%02d", number))"
        return title.isEmpty ? "\(frame) saved" : "\(frame) “\(title)” saved"
    }
}

/// The film-advance feel of a capture: one short tap of haptics.
private enum QuickCaptureFeedback {
    static func shutter() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred()
    }
}

/// The bar pinned under the roll log: the next frame's number, a title field and a shutter button.
/// One tap logs the frame without opening the editor — capacity never blocks it.
private struct QuickCaptureBar: View {
    let frameNumber: Int
    @Binding var title: String
    let onCapture: () -> Void

    private var numberText: String { String(format: "%02d", frameNumber) }

    var body: some View {
        HStack(spacing: 10) {
            numberBadge

            TextField("Frame title", text: $title)
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(Palette.ink)
                .tint(Palette.amber)
                .submitLabel(.done)
                .textInputAutocapitalization(.sentences)
                .onSubmit(onCapture)
                .padding(.vertical, 9)
                .padding(.horizontal, 10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Palette.ink.opacity(0.06)))

            shutterButton
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.55), radius: 10, y: 4)
        )
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    /// The number the shutter will use, so the roll reads as a run of exposures.
    private var numberBadge: some View {
        VStack(spacing: 0) {
            Text("FRAME")
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .kerning(0.6)
            Text(numberText)
                .font(.system(.footnote, design: .monospaced).weight(.bold))
                .contentTransition(.numericText())
        }
        .foregroundStyle(Palette.amber)
        .frame(minWidth: 32)
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8).fill(Palette.ink.opacity(0.07)))
        .animation(.snappy(duration: 0.25), value: frameNumber)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next frame, \(numberText)")
    }

    private var shutterButton: some View {
        Button(action: onCapture) {
            ZStack {
                Circle()
                    .strokeBorder(Palette.paper, lineWidth: 2)
                    .frame(width: 17, height: 17)
                Circle()
                    .fill(Palette.paper.opacity(0.3))
                    .frame(width: 9, height: 9)
            }
            .frame(width: 40, height: 40)
            .background(Circle().fill(Palette.amber))
            .overlay(Circle().strokeBorder(Palette.ink.opacity(0.12), lineWidth: 1))
            .shadow(color: Palette.shadow.opacity(0.35), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log frame \(numberText)")
        .accessibilityHint("Adds the frame with the title you typed")
    }
}

// MARK: - Selection

/// The bar pinned at the bottom of the log while frames are being selected: how many are
/// checkmarked, and the star, un-star and delete actions that apply to all of them at once.
private struct FrameSelectionBar: View {
    let countLine: String
    let isEnabled: Bool
    let onStar: () -> Void
    let onUnstar: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(countLine)
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(isEnabled ? Palette.amber : Palette.inkSecondary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Palette.ink.opacity(0.07)))
                .accessibilityHidden(true)

            Spacer(minLength: 0)

            actionButton(
                icon: "star",
                tint: Palette.amber,
                label: "Star the selected frames",
                action: onStar
            )

            actionButton(
                icon: "star.slash",
                tint: Palette.inkSecondary,
                label: "Unstar the selected frames",
                action: onUnstar
            )

            actionButton(
                icon: "trash",
                tint: Color(red: 0.72, green: 0.26, blue: 0.22),
                label: "Delete the selected frames",
                action: onDelete
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.55), radius: 10, y: 4)
        )
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private func actionButton(
        icon: String,
        tint: Color,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isEnabled ? tint : tint.opacity(0.35))
                .frame(width: 42, height: 34)
                .background(RoundedRectangle(cornerRadius: 10).fill(Palette.ink.opacity(0.07)))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }
}

/// The circle a frame carries in selection mode: an amber check once it is checkmarked, and a
/// quiet outline while it is not. It sits on rows and over contact sheet tiles alike.
private struct SelectionCheckmark: View {
    let isSelected: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(isSelected ? Palette.amber : Palette.paper.opacity(0.75))

            Circle()
                .strokeBorder(
                    isSelected ? Palette.amber : Palette.ink.opacity(0.35),
                    lineWidth: 1.5
                )

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.paper)
            }
        }
        .frame(width: 22, height: 22)
        .shadow(color: Palette.shadow.opacity(isSelected ? 0.4 : 0), radius: 3, y: 1)
        .accessibilityHidden(true)
    }
}

/// The short message that confirms what just happened — a frame saved, a roll duplicated —
/// floating above the bottom of the screen.
struct CaptureConfirmationPill: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Palette.amber)

            Text(text)
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(Palette.paper))
        .overlay(Capsule().strokeBorder(Palette.amber.opacity(0.6), lineWidth: 1))
        .shadow(color: Palette.shadow.opacity(0.6), radius: 6, y: 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Frame search

/// The field that filters the roll's timeline by frame title, note and exposure line as you type,
/// with a quiet count of the matches underneath while a search is active.
private struct FrameSearchField: View {
    @Binding var text: String
    let matchCount: Int
    let totalCount: Int

    private var isSearching: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// "3 of 12 frames" — how many frames the search found out of the whole roll.
    private var countLine: String {
        "\(matchCount) of \(totalCount) \(totalCount == 1 ? "frame" : "frames")"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.inkSecondary)

                TextField(
                    "Find a frame",
                    text: $text,
                    prompt: Text("Find a title, note or exposure")
                        .foregroundColor(Palette.inkSecondary)
                )
                .font(.subheadline)
                .foregroundStyle(Palette.ink)
                .tint(Palette.amber)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)

                if !text.isEmpty {
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { text = "" }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(Palette.inkSecondary.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear the frame search")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Palette.paper)
                    .shadow(color: Palette.shadow.opacity(0.4), radius: 4, y: 2)
            )

            if isSearching {
                Text(countLine)
                    .font(.system(.caption2, design: .monospaced).weight(.semibold))
                    .foregroundStyle(Palette.amber)
                    .kerning(0.5)
                    .contentTransition(.numericText())
                    .padding(.leading, 4)
                    .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.2), value: isSearching)
    }
}

/// The quiet state a search with no hits leaves behind, with a way back to the whole roll.
private struct NoMatchingFramesNotice: View {
    let query: String
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text("No frames match “\(query)”")
                .font(.system(.headline, design: .serif))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Text("Try another title, note or exposure, or clear the search to see the whole roll.")
                .font(.caption)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
                .foregroundStyle(Palette.inkSecondary)

            Button(action: onClear) {
                Text("Clear search")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.amber)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .overlay(Capsule().strokeBorder(Palette.amber.opacity(0.55), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

// MARK: - Export failure

private enum ExportFailure {
    case csv
    case contactSheet

    var title: String {
        switch self {
        case .csv: return "Couldn’t create the CSV"
        case .contactSheet: return "Couldn’t create the contact sheet"
        }
    }

    var message: String {
        switch self {
        case .csv: return "Rollmark couldn’t write the export file. Try again."
        case .contactSheet: return "Rollmark couldn’t render the contact sheet image. Try again."
        }
    }
}

// MARK: - Header card

private struct RollHeaderCard: View {
    let roll: Roll
    let onCancelReminder: () -> Void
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

            if let reminderDate = roll.reminderDate {
                reminderLine(for: reminderDate)
            }

            RollProgress(roll: roll)
                .padding(.top, 2)

            if let picksLine = roll.picksLine {
                HStack(spacing: 5) {
                    PickStar(size: 9)

                    Text(picksLine)
                        .font(.system(.caption2, design: .monospaced).weight(.semibold))
                        .foregroundStyle(Palette.inkSecondary)
                        .contentTransition(.numericText())

                    Spacer(minLength: 0)
                }
                .padding(.top, -3)
                .transition(.opacity)
            }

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

    /// The pending reminder as one quiet line, with a tap to drop it.
    private func reminderLine(for date: Date) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "bell.badge")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Palette.amber)

            Text("Reminder · \(RollReminders.dateLine(for: date))")
                .font(.system(.caption2, design: .monospaced).weight(.semibold))
                .foregroundStyle(Palette.inkSecondary)
                .lineLimit(1)

            Spacer(minLength: 0)

            Button(action: onCancelReminder) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.inkSecondary)
                    .padding(5)
                    .background(Circle().fill(Palette.ink.opacity(0.08)))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Cancel reminder")
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Palette.amber.opacity(0.12)))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Palette.amber.opacity(0.3), lineWidth: 1)
        )
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

// MARK: - Frame row

private struct FrameRow: View {
    let frame: Frame
    let isLast: Bool
    /// Whether the log is in selection mode, where the row shows a checkmark and no chevron.
    let isSelecting: Bool
    let isSelected: Bool
    /// Taps on a thumbnail report the photo's place in the frame, opening it full screen.
    let onOpenPhoto: (Int) -> Void

    private var exposureLine: String? { frame.exposureLine }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            TimelineColumn(number: frame.number, isLast: isLast)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(frame.title.isEmpty ? "Frame \(String(format: "%02d", frame.number))" : frame.title)
                        .font(.system(.subheadline, design: .serif).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)

                    if frame.isPick {
                        PickStar()
                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                    }
                }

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

                if !frame.photoIDs.isEmpty {
                    FramePhotoStrip(names: frame.photoIDs, onOpenPhoto: onOpenPhoto)
                        .allowsHitTesting(!isSelecting)
                }
            }

            Spacer(minLength: 0)

            if isSelecting {
                SelectionCheckmark(isSelected: isSelected)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
            } else {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Palette.inkSecondary.opacity(0.5))
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
    }
}

// MARK: - Picks

/// The small amber star that marks a starred frame on its timeline row.
private struct PickStar: View {
    var size: CGFloat = 11

    var body: some View {
        Image(systemName: "star.fill")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(Palette.amber)
            .accessibilityHidden(true)
    }
}

/// The amber star on a starred contact sheet tile, on its own dark chip so it reads over a photo.
private struct PickStarChip: View {
    var body: some View {
        Image(systemName: "star.fill")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Palette.amber)
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Palette.ink.opacity(0.85)))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Palette.paper.opacity(0.35), lineWidth: 0.5)
            }
            .accessibilityHidden(true)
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

// MARK: - Contact sheet tile

/// One frame as a square on the contact sheet: its first photo edge to edge, or a typographic
/// card with the frame number and title when it has none. The number badge sits over every tile.
struct FrameContactSheetTile: View {
    let frame: Frame

    private var numberText: String {
        String(format: "%02d", frame.number)
    }

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { frameContent }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Palette.ink.opacity(0.35), lineWidth: 1)
            }
            .overlay(alignment: .topLeading) {
                SpoolNumberBadge(frameNumber: frame.number)
                    .padding(6)
            }
            .overlay(alignment: .topTrailing) {
                if frame.isPick {
                    PickStarChip()
                        .padding(6)
                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
            }
            .shadow(color: Palette.ink.opacity(0.25), radius: 3, y: 2)
    }

    @ViewBuilder
    private var frameContent: some View {
        if let name = frame.photoIDs.first {
            FramePhotoImage(name: name, maxPixel: 420)
        } else {
            typographicCard
        }
    }

    /// The paper card a frame without a photo shows in its square.
    private var typographicCard: some View {
        ZStack {
            Palette.paper

            VStack(spacing: 3) {
                Text("FRAME")
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .kerning(0.8)
                    .foregroundStyle(Palette.amber)

                Text(numberText)
                    .font(.system(size: 22, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.ink.opacity(0.85))

                Rectangle()
                    .fill(Palette.ink.opacity(0.18))
                    .frame(width: 14, height: 1)
                    .padding(.vertical, 1)

                Text(frame.title.isEmpty ? "No title" : frame.title)
                    .font(.system(size: 10, weight: .medium, design: .serif))
                    .foregroundStyle(frame.title.isEmpty ? Palette.inkSecondary.opacity(0.65) : Palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 4)
            }
            .padding(6)
        }
    }
}

/// The small dark number badge on a contact sheet tile, with a pair of sprocket holes on each side.
struct SpoolNumberBadge: View {
    let frameNumber: Int

    var body: some View {
        HStack(spacing: 3) {
            sprockets

            Text(String(format: "%02d", frameNumber))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.paper)
                .frame(minWidth: 18)

            sprockets
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 6).fill(Palette.ink.opacity(0.9)))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Palette.paper.opacity(0.35), lineWidth: 0.5)
        }
    }

    private var sprockets: some View {
        VStack(spacing: 2) {
            ForEach(0..<2, id: \.self) { _ in
                Circle()
                    .fill(Palette.paper.opacity(0.5))
                    .frame(width: 2, height: 2)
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
    @State private var photoNames: [String]
    @State private var isPick: Bool

    @State private var photoPickerItems: [PhotosPickerItem] = []
    /// The frame's photos as the editor has them right now, opened full screen on one of them.
    @State private var photoViewer: FramePhotoViewerTarget?

    init(store: RollStore, rollID: UUID, frame: Frame?) {
        self.store = store
        self.rollID = rollID
        self.frame = frame
        _title = State(initialValue: frame?.title ?? "")
        _note = State(initialValue: frame?.note ?? "")
        _shutterSpeed = State(initialValue: frame?.shutterSpeed ?? "")
        _aperture = State(initialValue: frame?.aperture ?? "")
        _metering = State(initialValue: frame?.metering ?? "")
        _photoNames = State(initialValue: frame?.photoIDs ?? [])
        _isPick = State(initialValue: frame?.isPick ?? false)
    }

    private var frameNumber: Int {
        frame?.number ?? store.nextFrameNumber(for: rollID)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()

                GeometryReader { proxy in
                    let tileSide = max((proxy.size.width - 32 - 12) / 3, 56)

                    ScrollView {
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

                                exposureQuickPicks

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

                            photosSection(tileSide: tileSide)

                            if frame != nil {
                                Button(role: .destructive) {
                                    deleteFrame()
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
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .navigationTitle("Frame \(String(format: "%02d", frameNumber))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { cancel() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        withAnimation(.snappy(duration: 0.25)) {
                            isPick.toggle()
                        }
                    } label: {
                        Image(systemName: isPick ? "star.fill" : "star")
                    }
                    .tint(Palette.amber)
                    .accessibilityLabel(isPick ? "Remove this frame’s pick star" : "Star this frame as a pick")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
        .fullScreenCover(item: $photoViewer) { target in
            FrameViewerView(frame: target.frame, startIndex: target.startIndex)
        }
    }

    // MARK: Exposure quick-picks

    /// The common pairs, then the exposures this roll has used most recently, each once.
    private var quickPickPairs: [ExposurePair] {
        var pairs = ExposurePair.common
        var seen = Set(pairs.map(\.identifier))

        for pair in store.recentExposures(for: rollID) where seen.insert(pair.identifier).inserted {
            pairs.append(pair)
        }

        return pairs
    }

    /// One tap fills both the shutter and the aperture; typing still works as it always did.
    private var exposureQuickPicks: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(quickPickPairs) { pair in
                    let isApplied = pair.isApplied(aperture: aperture, shutterSpeed: shutterSpeed)

                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            aperture = pair.aperture
                            shutterSpeed = pair.shutterSpeed
                        }
                    } label: {
                        Text(pair.label)
                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(isApplied ? Palette.amber.opacity(0.22) : Palette.paper))
                            .overlay {
                                Capsule()
                                    .strokeBorder(
                                        isApplied ? Palette.amber.opacity(0.7) : Palette.ink.opacity(0.12),
                                        lineWidth: 1
                                    )
                            }
                            .foregroundStyle(isApplied ? Palette.amber : Palette.inkSecondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(pair.spokenLabel)
                    .accessibilityHint("Fills in the shutter and aperture")
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: Photos

    private func photosSection(tileSide: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("PHOTOS")
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(Palette.amber)
                    .kerning(1)
                if !photoNames.isEmpty {
                    Text("\(photoNames.count)")
                        .font(.system(.caption2, design: .monospaced).weight(.bold))
                        .foregroundStyle(Palette.paperMuted.opacity(0.75))
                }
                Spacer()
            }

            if photoNames.isEmpty {
                Text("No photos for this frame yet")
                    .font(.caption)
                    .italic()
                    .foregroundStyle(Palette.inkSecondary)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(tileSide), spacing: 6), count: 3), spacing: 6) {
                    ForEach(photoNames, id: \.self) { name in
                        photoTile(name, side: tileSide)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            PhotosPicker(selection: $photoPickerItems, maxSelectionCount: 20, matching: .images) {
                Label("Add photos", systemImage: "photo.badge.plus")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.paper)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Palette.amber))
            }
            .onChange(of: photoPickerItems) { _, items in
                storePicked(items)
            }
        }
    }

    private func photoTile(_ name: String, side: CGFloat) -> some View {
        FramePhotoImage(name: name, maxPixel: 640)
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Palette.ink.opacity(0.18), lineWidth: 0.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .onTapGesture { openViewer(startingAt: name) }
            .accessibilityLabel("Photo \(photoPosition(of: name)) of \(photoNames.count)")
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens it full screen")
            .overlay(alignment: .topTrailing) {
                Button {
                    removePhoto(name)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Palette.paper)
                        .padding(5)
                        .background(Circle().fill(Palette.ink.opacity(0.7)))
                }
                .buttonStyle(.borderless)
                .padding(4)
                .accessibilityLabel("Remove photo")
            }
    }

    /// Opens the full-screen viewer on one of the frame's photos, captioned as the editor reads now.
    private func openViewer(startingAt name: String) {
        guard let start = photoNames.firstIndex(of: name) else { return }
        photoViewer = FramePhotoViewerTarget(frame: readingFrame(), startIndex: start)
    }

    /// Where a photo sits in the frame, counting from one.
    private func photoPosition(of name: String) -> Int {
        (photoNames.firstIndex(of: name) ?? 0) + 1
    }

    /// The frame with everything the editor holds, saved or not, so the viewer's caption is current.
    private func readingFrame() -> Frame {
        var preview = frame ?? Frame(number: frameNumber, title: "")
        preview.title = title
        preview.note = note
        preview.shutterSpeed = shutterSpeed
        preview.aperture = aperture
        preview.metering = metering
        preview.photoIDs = photoNames
        preview.isPick = isPick
        return preview
    }

    private func removePhoto(_ name: String) {
        withAnimation(.snappy(duration: 0.25)) {
            photoNames.removeAll { $0 == name }
        }
    }

    private func storePicked(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        let picked = items

        Task { @MainActor in
            photoPickerItems = []
            var stored: [String] = []

            for item in picked {
                guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
                let name = await Task.detached(priority: .userInitiated) { () async -> String? in
                    FramePhotoStore.store(data: data)
                }.value

                if let name { stored.append(name) }
            }

            withAnimation(.snappy(duration: 0.3)) {
                photoNames.append(contentsOf: stored)
            }
        }
    }

    // MARK: Saving

    private var originalPhotoNames: [String] { frame?.photoIDs ?? [] }

    private func save() {
        var saved = frame ?? Frame(number: frameNumber, title: "")
        saved.title = title
        saved.note = note
        saved.shutterSpeed = shutterSpeed
        saved.aperture = aperture
        saved.metering = metering
        saved.photoIDs = photoNames
        saved.isPick = isPick

        let removed = originalPhotoNames.filter { !photoNames.contains($0) }
        FramePhotoStore.delete(names: removed)

        if frame == nil {
            store.addFrame(saved, to: rollID)
        } else {
            store.updateFrame(saved, in: rollID)
        }
        dismiss()
    }

    private func cancel() {
        let added = photoNames.filter { !originalPhotoNames.contains($0) }
        FramePhotoStore.delete(names: added)
        dismiss()
    }

    private func deleteFrame() {
        FramePhotoStore.delete(names: photoNames)
        if let frame {
            store.deleteFrame(frame.id, in: rollID)
        }
        dismiss()
    }
}