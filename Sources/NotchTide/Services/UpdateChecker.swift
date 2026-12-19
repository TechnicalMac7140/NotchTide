import AppKit

/// Looks for a newer release on GitHub. The repository is public, so the
/// releases list needs no account. The check runs at launch at most once a day,
/// and on demand from the menu or the settings window.
@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()
    static let repository = "TechnicalMac7140/NotchTide"

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3.1"
    }

    private static let lastCheckKey = "UpdateChecker.lastCheck"
    private static let checkInterval: TimeInterval = 24 * 60 * 60

    private var isChecking = false

    /// At launch: once a day, and silent when the app is up to date.
    func startAutomaticChecks() {
        let last = UserDefaults.standard.double(forKey: Self.lastCheckKey)
        guard Date().timeIntervalSince1970 - last > Self.checkInterval else { return }
        check(silent: true)
    }

    /// `silent` hides the "up to date" and "cannot check" dialogs.
    func check(silent: Bool = false) {
        guard !isChecking else { return }
        isChecking = true
        // Record the attempt, not only the success: no network must not start a
        // new request at every launch.
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)

        Task {
            defer { isChecking = false }

            guard let latest = await latestRelease() else {
                if !silent { showUnavailable() }
                return
            }
            if Self.isNewer(latest.tag, than: Self.version) {
                showUpdate(latest)
            } else if !silent {
                showUpToDate()
            }
        }
    }

    /// "v2.0.1" is newer than "2.0". Numbers are compared one by one.
    static func isNewer(_ tag: String, than current: String) -> Bool {
        let remote = numbers(in: tag)
        let local = numbers(in: current)
        for index in 0 ..< max(remote.count, local.count) {
            let left = index < remote.count ? remote[index] : 0
            let right = index < local.count ? local[index] : 0
            if left != right { return left > right }
        }
        return false
    }

    private static func numbers(in version: String) -> [Int] {
        version.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    }

    private func latestRelease() async -> (tag: String, name: String)? {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.repository)/releases")
        else { return nil }

        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("NotchTide/\(Self.version)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 8

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let releases = try JSONDecoder().decode([Release].self, from: data)
            // The list is newest first. Beta releases (pre-release) count too.
            guard let release = releases.first(where: { !$0.draft }) else { return nil }
            return (release.tagName, release.name ?? release.tagName)
        } catch {
            return nil
        }
    }

    private func showUpdate(_ latest: (tag: String, name: String)) {
        let alert = NSAlert()
        alert.messageText = "La version \(latest.name) est disponible"
        alert.informativeText = "Vous utilisez la version \(Self.version). La nouvelle version est sur GitHub.\n\nL'app ne s'installe pas seule : téléchargez le fichier sur la page des versions."
        alert.addButton(withTitle: "Ouvrir la page des versions")
        alert.addButton(withTitle: "Plus tard")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            openReleases()
        }
    }

    private func showUpToDate() {
        let alert = NSAlert()
        alert.messageText = "NotchTide est à jour"
        alert.informativeText = "Version \(Self.version)."
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func showUnavailable() {
        let alert = NSAlert()
        alert.messageText = "Vérification impossible"
        alert.informativeText = "GitHub n'a pas répondu. Vérifiez la connexion, puis réessayez. Vous pouvez aussi ouvrir la page des versions dans le navigateur."
        alert.addButton(withTitle: "Ouvrir la page")
        alert.addButton(withTitle: "Annuler")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            openReleases()
        }
    }

    private func openReleases() {
        guard let url = URL(string: "https://github.com/\(Self.repository)/releases") else { return }
        NSWorkspace.shared.open(url)
    }

    private struct Release: Decodable {
        var tagName: String
        var name: String?
        var draft: Bool

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case name
            case draft
        }
    }
}
