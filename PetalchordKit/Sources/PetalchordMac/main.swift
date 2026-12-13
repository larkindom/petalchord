import AppKit
import PetalchordKit
import SwiftUI

struct PetalchordMac: App {
    var body: some Scene {
        // the window's content is the part of an iPhone screen an app gets: 393 × 852 points less the status bar
        // and home indicator (59 + 34) on an iPhone 15 or 16, down to an iPhone SE's 375 × 647
        WindowGroup("Petalchord") { ContentView().frame(minWidth: 375, minHeight: 647) }
            .defaultSize(width: 393, height: 759 + 28)   // + the title bar
            .commands {
                CommandMenu("Feedback") {
                    Button("Leave feedback on this screen…") { Feedback.leave() }
                        .keyboardShortcut("f", modifiers: [.command, .shift])
                }
            }
    }
}

// run from Terminal without an app bundle: make it a normal app with a window and a Dock icon
NSApplication.shared.setActivationPolicy(.regular)
NSApplication.shared.activate(ignoringOtherApps: true)
// open at iPhone size every time, not at the size macOS remembers from the last run
for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("NSWindow Frame") {
    UserDefaults.standard.removeObject(forKey: key)
}
print("Petalchord preview. Press ⌘⇧F to leave feedback; it goes to \(Feedback.folder.path)/FEEDBACK.md")
PetalchordMac.main()
