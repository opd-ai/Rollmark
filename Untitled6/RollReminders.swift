import SwiftUI
import UIKit
import UserNotifications

// MARK: - Scheduling

/// How a reminder ended up: set, refused for want of permission, or failed on the way to the system.
enum RollReminderOutcome {
    case scheduled
    case permissionDenied
    case failed
}

/// The local notification that reminds the user to develop a roll: the copy it carries, how it
/// reads on the roll card, and the scheduling behind it. One notification per roll, so a new
/// reminder replaces the one already waiting.
enum RollReminders {
    static func notificationID(for rollID: UUID) -> String {
        "rollmark.reminder.\(rollID.uuidString)"
    }

    /// "Roll 04 — Cornwall is ready to develop"
    static func message(for roll: Roll) -> (title: String, body: String) {
        let number = String(format: "%02d", roll.number)
        return (
            "Roll \(number) — \(roll.title) is ready to develop",
            "Open the roll to check your frames before the tank."
        )
    }

    /// How a reminder reads on the roll card: "Tomorrow, 9:00 AM", "Wed, 12 Jun, 9:00 AM".
    static func dateLine(for date: Date) -> String {
        let calendar = Calendar.current
        let time = date.formatted(date: .omitted, time: .shortened)

        if calendar.isDateInToday(date) { return "Today, \(time)" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow, \(time)" }

        let day = date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return "\(day), \(time)"
    }

    /// The same day without the relative word, for the reminder options: "Wed, 12 Jun · 9:00 AM".
    static func shortLine(for date: Date) -> String {
        let day = date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let time = date.formatted(date: .omitted, time: .shortened)
        return "\(day) · \(time)"
    }

    /// Nine in the morning, the hour a quick reminder lands on.
    private static func morning(of date: Date) -> Date {
        Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
    }

    /// The morning `days` from now, behind the "tomorrow / in three days / in a week" picks.
    static func date(daysFromNow days: Int, from now: Date = Date()) -> Date {
        let target = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
        return morning(of: target)
    }

    /// Asks for notification permission the first time, and says whether reminders may be shown.
    static func requestAuthorizationIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()

        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        default:
            return false
        }
    }

    /// Sets the roll's reminder, replacing whatever was waiting for it.
    static func schedule(for roll: Roll, at date: Date) async -> RollReminderOutcome {
        guard await requestAuthorizationIfNeeded() else { return .permissionDenied }

        let center = UNUserNotificationCenter.current()
        let copy = message(for: roll)

        let content = UNMutableNotificationContent()
        content.title = copy.title
        content.body = copy.body
        content.sound = .default
        content.threadIdentifier = "rollmark.roll.\(roll.id.uuidString)"

        // A date the user picked that has just slipped past still deserves to fire soon.
        let fireDate = max(date, Date().addingTimeInterval(60))
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(
            identifier: notificationID(for: roll.id),
            content: content,
            trigger: trigger
        )

        do {
            try await center.add(request)
            return .scheduled
        } catch {
            return .failed
        }
    }

    /// Drops whatever is waiting for this roll, delivered or not.
    static func cancel(for rollID: UUID) {
        let center = UNUserNotificationCenter.current()
        let identifier = notificationID(for: rollID)
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}

// MARK: - Delivery

/// Holds the notification delegate so a reminder still shows when Rollmark happens to be open.
final class RollmarkAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

// MARK: - Reminder choices

/// The four ways to pick a reminder day.
enum RollReminderPick: String, CaseIterable, Identifiable {
    case tomorrow
    case threeDays
    case nextWeek
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tomorrow: return "Tomorrow"
        case .threeDays: return "In three days"
        case .nextWeek: return "In a week"
        case .custom: return "Custom date"
        }
    }

    var icon: String {
        switch self {
        case .tomorrow: return "sunrise"
        case .threeDays: return "calendar"
        case .nextWeek: return "calendar.badge.clock"
        case .custom: return "calendar.badge.plus"
        }
    }

    /// How many days from now a quick pick lands on; nil when the user picks the day themselves.
    var daysFromNow: Int? {
        switch self {
        case .tomorrow: return 1
        case .threeDays: return 3
        case .nextWeek: return 7
        case .custom: return nil
        }
    }
}

// MARK: - Reminder sheet

/// Asks when to be reminded, then schedules the notification that names the roll.
struct RollReminderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @ObservedObject var store: RollStore
    let roll: Roll

    @State private var pick: RollReminderPick
    @State private var customDate: Date
    @State private var isSetting = false
    @State private var failure: ReminderFailure?

    init(store: RollStore, roll: Roll) {
        self.store = store
        self.roll = roll

        let pending = roll.reminderDate.flatMap { $0 > Date() ? $0 : nil }
        _pick = State(initialValue: pending == nil ? .tomorrow : .custom)
        _customDate = State(initialValue: pending ?? RollReminders.date(daysFromNow: 3))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        rollHeading

                        FormCard(title: "When") {
                            VStack(spacing: 0) {
                                ForEach(RollReminderPick.allCases) { option in
                                    optionRow(option)

                                    if option != RollReminderPick.allCases.last {
                                        rowDivider
                                    } else if pick == .custom {
                                        rowDivider
                                        customDateRow
                                    }
                                }
                            }
                        }

                        if let pending = pendingReminder {
                            Text("Replaces the reminder set for \(RollReminders.dateLine(for: pending)).")
                                .font(.caption)
                                .foregroundStyle(Palette.paperMuted)
                                .padding(.horizontal, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        setButton
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Remind me to develop")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .alert(
            failure?.title ?? "",
            isPresented: Binding(
                get: { failure != nil },
                set: { newValue in
                    if !newValue { failure = nil }
                }
            ),
            presenting: failure
        ) { reason in
            if reason == .permission {
                Button("Open Settings") { openSettings() }
            }
            Button("OK", role: .cancel) {}
        } message: { reason in
            Text(reason.message)
        }
    }

    // MARK: Pieces

    private var pendingReminder: Date? {
        guard let date = roll.reminderDate, date > Date() else { return nil }
        return date
    }

    private var rollHeading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("ROLL \(String(format: "%02d", roll.number))")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Palette.amber)
                .kerning(1)

            Text(roll.title)
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(Palette.paper)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func optionRow(_ option: RollReminderPick) -> some View {
        let isSelected = pick == option

        return Button {
            withAnimation(.snappy(duration: 0.25)) { pick = option }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: option.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 18)
                    .foregroundStyle(isSelected ? Palette.amber : Palette.inkSecondary)

                VStack(alignment: .leading, spacing: 1) {
                    Text(option.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)

                    Text(optionDetail(option))
                        .font(.system(.caption2, design: .monospaced).weight(.medium))
                        .foregroundStyle(Palette.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isSelected ? Palette.amber : Palette.inkSecondary.opacity(0.4))
            }
            .padding(.vertical, 9)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Palette.amber.opacity(0.12) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func optionDetail(_ option: RollReminderPick) -> String {
        if let days = option.daysFromNow {
            return RollReminders.shortLine(for: RollReminders.date(daysFromNow: days))
        }
        return pick == .custom ? RollReminders.shortLine(for: customDate) : "Pick a day and a time"
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Palette.ink.opacity(0.10))
            .frame(height: 1)
            .padding(.leading, 10)
    }

    /// The day and time of a custom reminder, laid out on the paper card.
    private var customDateRow: some View {
        DatePicker(
            "Remind me on",
            selection: $customDate,
            in: Date().addingTimeInterval(60)...,
            displayedComponents: [.date, .hourAndMinute]
        )
        .datePickerStyle(.compact)
        .tint(Palette.amber)
        .environment(\.colorScheme, .light)
        .padding(.vertical, 10)
        .padding(.horizontal, 10)
        .transition(.opacity)
    }

    private var setButton: some View {
        Button(action: setReminder) {
            HStack(spacing: 8) {
                if isSetting {
                    ProgressView()
                        .tint(Palette.paper)
                } else {
                    Image(systemName: "bell.badge")
                        .font(.subheadline.weight(.semibold))

                    Text(pendingReminder == nil ? "Set reminder" : "Replace reminder")
                        .font(.headline)
                }
            }
            .foregroundStyle(Palette.paper)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.amber))
        }
        .buttonStyle(.plain)
        .disabled(isSetting)
    }

    // MARK: Setting

    private var chosenDate: Date {
        if let days = pick.daysFromNow {
            return RollReminders.date(daysFromNow: days)
        }
        return max(customDate, Date().addingTimeInterval(60))
    }

    private func setReminder() {
        guard !isSetting else { return }
        let date = chosenDate
        isSetting = true

        Task { @MainActor in
            let outcome = await RollReminders.schedule(for: roll, at: date)
            isSetting = false

            switch outcome {
            case .scheduled:
                if var updated = store.rolls.first(where: { $0.id == roll.id }) {
                    updated.reminderDate = date
                    withAnimation(.snappy(duration: 0.3)) {
                        store.update(updated)
                    }
                }
                dismiss()
            case .permissionDenied:
                failure = .permission
            case .failed:
                failure = .scheduling
            }
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}

// MARK: - Failures

private enum ReminderFailure: Equatable {
    case permission
    case scheduling

    var title: String {
        switch self {
        case .permission: return "Notifications are off"
        case .scheduling: return "Couldn’t set the reminder"
        }
    }

    var message: String {
        switch self {
        case .permission:
            return "Rollmark needs notifications to remind you. Turn them on for Rollmark in Settings, then try again."
        case .scheduling:
            return "The reminder couldn’t be scheduled. Try again."
        }
    }
}
