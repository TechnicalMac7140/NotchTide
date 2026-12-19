import SwiftUI

enum Theme {
    static let panelWidth: CGFloat = 620
    static let panelHeight: CGFloat = 240
    static let panelCornerRadius: CGFloat = 28

    /// Black wings that sit left and right of the notch when music plays.
    static let wingWidth: CGFloat = 74
    static let compactExtraHeight: CGFloat = 3
    static let compactCornerRadius: CGFloat = 14
    static let idleCornerRadius: CGFloat = 9

    /// Notification alert: the island grows down to show title and body.
    static let notificationWidth: CGFloat = 356
    static let notificationHeight: CGFloat = 64
    static let notificationExtraHeight: CGFloat = 44
    static let notificationCornerRadius: CGFloat = 20

    /// Screens without a notch: a floating pill at rest, a wider one with music.
    /// The live pill is a little wider and a little thinner than in 3.0.
    static let notchlessIdleWidth: CGFloat = 120
    static let notchlessIdleHeight: CGFloat = 18
    static let notchlessLiveWidth: CGFloat = 194
    static let notchlessLiveHeight: CGFloat = 28
    /// Space between the top edge and the floating pill on an external screen.
    static let pillTopGap: CGFloat = 8

    static let primary = Color.white
    static let secondary = Color.white.opacity(0.62)
    /// Charging green, for the alert shown when the charger goes in.
    static let charging = Color(red: 0.22, green: 0.90, blue: 0.46)
    /// Battery low, in the same alert.
    static let warning = Color(red: 1.0, green: 0.62, blue: 0.26)
    /// Filled heart on the music controls.
    static let favorite = Color(red: 1.0, green: 0.34, blue: 0.44)
    static let tertiary = Color.white.opacity(0.38)
    static let bar = Color.white.opacity(0.14)
    static let surface = Color.white.opacity(0.08)
}

/// One source of truth for the island geometry:
/// the view draws it, the panel controller uses it for the hover area.
enum IslandMetrics {
    static func compactSize(
        hasNotch: Bool,
        notchWidth: CGFloat,
        notchHeight: CGFloat,
        isLive: Bool,
        hasNotification: Bool = false,
        scale: CGFloat = 1
    ) -> CGSize {
        let scale = min(max(scale, 0.7), 1.3)
        if hasNotch {
            let wingHeight = min(max(notchHeight, 24), 40)
            let wing = Theme.wingWidth * scale
            if hasNotification {
                return CGSize(
                    width: notchWidth + wing * 2,
                    height: wingHeight + Theme.notificationExtraHeight * scale
                )
            }
            let width = notchWidth + (isLive ? wing * 2 : 0)
            let height = wingHeight + (isLive ? Theme.compactExtraHeight * scale : 2)
            return CGSize(width: width, height: height)
        }

        if hasNotification {
            return CGSize(width: Theme.notificationWidth * scale, height: Theme.notificationHeight * scale)
        }

        return isLive
            ? CGSize(width: Theme.notchlessLiveWidth * scale, height: Theme.notchlessLiveHeight * scale)
            : CGSize(width: Theme.notchlessIdleWidth * scale, height: Theme.notchlessIdleHeight * scale)
    }

    static func cornerRadius(
        isExpanded: Bool,
        isLive: Bool,
        hasNotification: Bool = false
    ) -> CGFloat {
        if isExpanded { return Theme.panelCornerRadius }
        if hasNotification { return Theme.notificationCornerRadius }
        return isLive ? Theme.compactCornerRadius : Theme.idleCornerRadius
    }
}
