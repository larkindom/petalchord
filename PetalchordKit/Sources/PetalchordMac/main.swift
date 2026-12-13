import AppKit
import PetalchordKit
import SwiftUI

struct PetalchordMac: App {
    var body: some Scene {
        WindowGroup("Petalchord") { ContentView().frame(minWidth: 420, minHeight: 800) }
    }
}

// run from Terminal without an app bundle: make it a normal app with a window and a Dock icon
NSApplication.shared.setActivationPolicy(.regular)
NSApplication.shared.activate(ignoringOtherApps: true)
PetalchordMac.main()
