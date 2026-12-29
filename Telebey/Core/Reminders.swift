import BackgroundTasks
import Foundation
import UserNotifications

/// Notifications the phone makes itself: two days before a plan ends, and for news the app finds when iOS lets it look in the background.
/// Nothing is pushed from a server.
enum Reminders {
    static let setting = "remindBeforePlanEnds"
    static var isOn: Bool { UserDefaults.standard.bool(forKey: setting) }

    /// Asks for permission. Returns false when the person said no.
    static func allow() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func moment(for line: Line, now: Date = Date()) -> Date? {
        guard line.status == .active, let end = line.expiresAt else { return nil }
        let moment = end.addingTimeInterval(-2 * 86_400)
        return moment > now ? moment : nil
    }

    static func update(for lines: [Line]) async {
        clear()
        guard isOn else { return }
        for line in lines {
            guard let moment = moment(for: line), let end = line.expiresAt else { continue }
            let content = UNMutableNotificationContent()
            content.title = L("Your plan ends in two days")
            content.body = L("{line} runs until {date}. Renew it to stay online.", ["line": line.title, "date": Format.date(end)])
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: moment)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: line.id, content: content, trigger: trigger))
        }
    }

    // MARK: News

    /// Also in Info.plist.
    static let task = "com.telebey.app.refresh"
    private static let toldKey = "lastNoticeTold"

    /// iOS decides when, half an hour from now at the earliest.
    static func planCheck() {
        guard isOn else { return }
        let request = BGAppRefreshTaskRequest(identifier: task)
        request.earliestBeginDate = Date().addingTimeInterval(30 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Whatever the app has loaded while open doesn't need a notification any more.
    static func seen(_ notices: [Notice]) {
        guard let newest = notices.map(\.createdAt).max() else { return }
        UserDefaults.standard.set(newest.timeIntervalSince1970, forKey: toldKey)
    }

    static func news(in notices: [Notice], since: Date) -> [Notice] {
        notices.filter { !$0.read && !$0.isAboutEnding && $0.createdAt > since }.sorted { $0.createdAt < $1.createdAt }
    }

    static func check(_ api: API) async {
        planCheck()
        guard isOn, let notices = try? await api.notices() else { return }
        for notice in news(in: notices, since: Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: toldKey))) {
            let content = UNMutableNotificationContent()
            content.title = notice.shownTitle
            content.body = notice.shownText
            content.sound = .default
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: notice.id, content: content, trigger: nil))
        }
        seen(notices)
    }

    static func clear() { UNUserNotificationCenter.current().removeAllPendingNotificationRequests() }
}
