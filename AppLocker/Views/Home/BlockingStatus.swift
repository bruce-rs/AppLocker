import SwiftUI

/// What the home screen's status card shows at a given moment.
struct BlockingStatus {
    enum Kind {
        case off, blocked, allowed, emergency
    }

    let kind: Kind
    let title: String
    let detail: String

    init(settings: LockSettings, date: Date) {
        let minute = Blocker.minuteOfDay(date)

        if !settings.isEnabled {
            kind = .off
            title = "Off"
            detail = if !settings.hasSelection {
                "Choose apps to lock first"
            } else if settings.nfcKeys.isEmpty {
                "Register an NFC tag to turn blocking on"
            } else {
                "Locked apps can be used freely"
            }
        } else if let until = settings.emergencyUntil, until > date {
            let minutesLeft = Int((until.timeIntervalSince(date) / 60).rounded(.up))
            kind = .emergency
            title = "Emergency unlock"
            detail = "Until \(until.formatted(date: .omitted, time: .shortened)) · \(DurationText.minutes(minutesLeft)) left"
        } else if let window = Blocker.currentWindow(settings, at: date) {
            let minutesLeft = (window.end - minute + AllowedWindow.minutesPerDay) % AllowedWindow.minutesPerDay
            kind = .allowed
            title = "Allowed"
            detail = "Until \(AllowedWindow.format(window.end)) · \(DurationText.minutes(minutesLeft)) left"
        } else {
            kind = .blocked
            title = "Blocked"
            detail = Blocker.nextWindow(settings, from: date).map { window in
                "Opens at \(AllowedWindow.format(window.start)) · in \(DurationText.minutes(window.minutesUntilStart(from: minute)))"
            } ?? "No allowed windows"
        }
    }

    var symbol: String {
        switch kind {
        case .off: "lock.open"
        case .blocked: "lock.fill"
        case .allowed: "lock.open.fill"
        case .emergency: "exclamationmark.shield.fill"
        }
    }

    var tint: Color {
        switch kind {
        case .off: .gray
        case .blocked: .orange
        case .allowed: .green
        case .emergency: .red
        }
    }
}
