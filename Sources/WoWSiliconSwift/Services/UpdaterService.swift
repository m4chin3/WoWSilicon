import AppKit

@MainActor
enum LocalBuild {
    static func showInfo() {
        let alert = NSAlert()
        alert.messageText = "WoWSilicon + MoP"
        alert.informativeText = "Local build based on 3.2.2. Rebuild with tools/build-fork.sh to update this copy. Automatic updates are disabled."
        alert.runModal()
    }
}
