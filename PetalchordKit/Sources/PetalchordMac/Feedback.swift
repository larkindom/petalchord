import AppKit

/// ⌘⇧F in the preview: a picture of the window plus your note, appended to feedback/FEEDBACK.md in the repo.
enum Feedback {
    // the preview always runs from a checkout, so the repo is found from this file's place in it
    static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("feedback", isDirectory: true)

    @MainActor static func leave() {
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: \.isVisible),
              let view = window.contentView else { return }
        let picture = snapshot(view)   // taken before the note box covers the screen

        let alert = NSAlert()
        alert.messageText = "Feedback on this screen"
        alert.informativeText = "What's confusing, missing or in the way? A picture of the window is saved with your note."
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x: 0, y: 0, width: 320, height: 120)
        scroll.borderType = .bezelBorder
        let text = scroll.documentView as! NSTextView
        alert.accessoryView = scroll
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = text
        alert.beginSheetModal(for: window) { response in
            guard response == .alertFirstButtonReturn else { return }
            do {
                try save(note: text.string, picture: picture)
            } catch {
                // keep the note on screen so it can be copied rather than lost
                let failed = NSAlert()
                failed.messageText = "Couldn't save the feedback"
                failed.informativeText = "\(error.localizedDescription)\n\nYour note:\n\(text.string)"
                failed.runModal()
            }
        }
    }

    static func snapshot(_ view: NSView) -> Data? {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
    }

    static func save(note: String, picture: Data?, at date: Date = .now) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let name = format.string(from: date)
        var entry = "\n## \(date.formatted(date: .abbreviated, time: .standard))\n\n\(note.trimmingCharacters(in: .whitespacesAndNewlines))\n"
        if let picture {
            try picture.write(to: folder.appendingPathComponent("\(name).png"))
            entry += "\n![](\(name).png)\n"
        }
        let log = folder.appendingPathComponent("FEEDBACK.md")
        if !FileManager.default.fileExists(atPath: log.path) {
            try Data("# Petalchord feedback\n\nOldest first. Each entry has the note and a picture of the window.\n".utf8).write(to: log)
        }
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(entry.utf8))
    }
}
