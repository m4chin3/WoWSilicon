import AppKit

@MainActor
enum LocalBuild {
    static let releasesPage = URL(string: "https://github.com/m4chin3/WoWSilicon/releases")!
    private static var isChecking = false

    static func showInfo() {
        let alert = NSAlert()
        alert.messageText = "WoWSilicon \(appVersion)" + (appBuild.map { " (\($0))" } ?? "")
        alert.informativeText = "PandaSilicon fork with Whitemane MoP support, based on WoWSilicon 3.2.2. It has no telemetry and only looks for new builds when you ask."
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Check for New Build")
        alert.addButton(withTitle: "Open Releases Page")
        NSApp.activate()
        switch alert.runModal() {
        case .alertSecondButtonReturn: checkForNewBuild()
        case .alertThirdButtonReturn: NSWorkspace.shared.open(releasesPage)
        default: break
        }
    }

    static func checkForNewBuild() {
        guard !isChecking else { return }
        isChecking = true
        Task {
            let alert = NSAlert()
            var page = releasesPage
            do {
                let release = try await NewBuildCheck.latestRelease()
                if NewBuildCheck.isNewer(release.build, than: appBuild ?? "0") {
                    page = release.page
                    alert.messageText = "Build \(release.build) Is Available"
                    alert.informativeText = "You have build \(appBuild ?? "unknown"). Download the new one from GitHub and drag it to Applications."
                    alert.addButton(withTitle: "Open Download Page")
                    alert.addButton(withTitle: "Later")
                } else {
                    alert.messageText = "No New Build"
                    alert.informativeText = "You have build \(appBuild ?? "unknown"). The latest on GitHub is \(release.build)."
                }
            } catch {
                alert.alertStyle = .warning
                alert.messageText = "Could Not Check for a New Build"
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: "Open Releases Page")
                alert.addButton(withTitle: "Cancel")
            }
            isChecking = false
            NSApp.activate()
            if alert.runModal() == .alertFirstButtonReturn, alert.buttons.count > 1 { NSWorkspace.shared.open(page) }
        }
    }
}

/// Asks GitHub for the fork's latest release. Only runs when the user asks.
enum NewBuildCheck {
    struct Release: Equatable {
        let build: String
        let page: URL
    }

    static func latestRelease() async throws -> Release {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/m4chin3/WoWSilicon/releases/latest")!,
                                 timeoutInterval: 10)
        // The defaults would include the macOS version and preferred languages.
        request.setValue("WoWSilicon", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw SetupError("GitHub answered with status \(status). Try again later.") }
        return try release(from: data)
    }

    static func release(from data: Data) throws -> Release {
        struct Reply: Decodable {
            let tag_name: String
            let html_url: URL
        }
        // Tags look like m4chin3-3.2.2-30202.6 and end with the build number.
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data),
              let build = reply.tag_name.split(separator: "-").last.map(String.init),
              build.range(of: #"^[0-9]+(\.[0-9]+)*$"#, options: .regularExpression) != nil,
              reply.html_url.scheme == "https", reply.html_url.host == "github.com",
              reply.html_url.path.hasPrefix("/m4chin3/WoWSilicon/") else {
            throw SetupError("GitHub’s answer did not include a build number.")
        }
        return Release(build: build, page: reply.html_url)
    }

    static func isNewer(_ build: String, than current: String) -> Bool {
        current.compare(build, options: .numeric) == .orderedAscending
    }
}
