import AppKit
import MaclovingOnboarding
import SwiftUI
import Darwin
import MaclovingKit
import PeekPackKit

/// `PEEKPACK_BENCHMARK=<folder>` runs the brief's performance targets against the large fixtures in
/// that folder (script/make-fixtures.py --large), prints the results and quits before any window opens.
@MainActor
enum Benchmark {
    static func runIfRequested() {
        writeSettingsIfRequested()
        renderPreviewsIfRequested()
        renderOnboardingIfRequested()
        renderMainIfRequested()
        guard let folder = ProcessInfo.processInfo.environment["PEEKPACK_BENCHMARK"] else { return }
        let dir = URL(fileURLWithPath: folder)
        var lines: [String] = ["PeekPack benchmark, \(configuration) build, footprint at start \(footprint()) MB"]
        let settings = PeekSettings()

        func time(_ label: String, _ body: () -> Void) {
            let clock = ContinuousClock()
            let elapsed = clock.measure(body)
            let ms = Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1000
            lines.append(String(format: "%@: %.0f ms, footprint %d MB", label, ms, footprint()))
        }

        for (name, label) in [("big.swift", "1 MB Swift file, prepared and laid out"), ("big.csv", "50 MB CSV, first rows shown"), ("huge.log", "500 MB log, first part shown")] {
            let url = dir.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { lines.append("\(name): missing"); continue }
            time(label) {
                let model = PreviewLoader.load(url, settings: settings)
                let controller = PreviewViewController()
                controller.view.frame = NSRect(x: 0, y: 0, width: 860, height: 640)
                controller.show(model)
                controller.view.layoutSubtreeIfNeeded()
                if let text = find(NSTextView.self, in: controller.view), let layout = text.layoutManager, let container = text.textContainer {
                    // Lay out the first screenful, as Quick Look would on first display.
                    _ = layout.glyphRange(forBoundingRect: NSRect(x: 0, y: 0, width: 860, height: 640), in: container)
                }
                if let table = find(NSTableView.self, in: controller.view) {
                    for row in 0..<min(table.numberOfRows, 40) { _ = table.rowView(atRow: row, makeIfNecessary: true) }
                }
            }
        }
        // Scrolling a big CSV: decode rows far down the file.
        if FileManager.default.fileExists(atPath: dir.appendingPathComponent("big.csv").path), let table = try? CSVTable(url: dir.appendingPathComponent("big.csv")) {
            time("50 MB CSV, index whole file") { while !table.indexMore(rows: 100_000) {} }
            time("50 MB CSV, decode 10,000 rows spread over the file") {
                let step = max(1, table.rowCount / 10_000)
                for i in stride(from: 0, to: table.rowCount, by: step) { _ = table.row(i) }
            }
            lines.append("rows: \(table.rowCount)")
        }
        print(lines.joined(separator: "\n"))
        fflush(stdout)
        exit(0)
    }

    /// `PEEKPACK_WRITE_SETTINGS='<json>'` saves those settings exactly as the Setting page does (through
    /// the App Group) and quits without opening a window. Used to test that the extensions pick them up.
    static func writeSettingsIfRequested() {
        guard let json = ProcessInfo.processInfo.environment["PEEKPACK_WRITE_SETTINGS"] else { return }
        let settings = (try? JSONDecoder().decode(PeekSettings.self, from: Data(json.utf8))) ?? PeekSettings()
        let saved = SettingsStore().save(settings)
        print(saved ? "Saved settings: theme \(settings.theme.rawValue), font \(settings.codeFont.rawValue) \(Int(settings.fontSize)), off: \(settings.disabledTypes.map(\.rawValue).sorted())" : "Not saved")
        fflush(stdout)
        exit(saved ? 0 : 1)
    }

    /// `PEEKPACK_RENDER_PREVIEWS=<fixtures folder>` draws the preview of every file in it, light and dark,
    /// into offscreen windows that are never shown, writes PNGs to the app's temporary folder
    /// (`…/Containers/com.macloving.peekpack/Data/tmp/previews`) and quits.
    static func renderPreviewsIfRequested() {
        guard let folder = ProcessInfo.processInfo.environment["PEEKPACK_RENDER_PREVIEWS"] else { return }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("previews")
        try? FileManager.default.removeItem(at: out)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let files = (FileManager.default.enumerator(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { !$0.hasDirectoryPath && $0.lastPathComponent != ".DS_Store" }
            .sorted { $0.path < $1.path }
        let settings = SettingsStore().load()
        var count = 0
        for url in files {
            let model = PreviewLoader.load(url, settings: settings, ignoreDisabled: true)
            for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let controller = PreviewViewController()
                let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 560), styleMask: [.borderless], backing: .buffered, defer: true)
                window.appearance = NSAppearance(named: appearance)
                window.contentViewController = controller
                controller.show(model)
                controller.view.frame = NSRect(x: 0, y: 0, width: 820, height: 560)
                controller.view.layoutSubtreeIfNeeded()
                if let table = find(NSTableView.self, in: controller.view) {
                    for row in 0..<min(table.numberOfRows, 30) { _ = table.rowView(atRow: row, makeIfNecessary: true) }
                    table.layoutSubtreeIfNeeded()
                }
                guard let rep = controller.view.bitmapImageRepForCachingDisplay(in: controller.view.bounds) else { continue }
                controller.view.cacheDisplay(in: controller.view.bounds, to: rep)
                let base = url.deletingPathExtension().lastPathComponent + (url.pathExtension.isEmpty ? "" : "-" + url.pathExtension)
                try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("preview-\(base)-\(name).png"))
                count += 1
            }
        }
        print("Rendered \(count) previews to \(out.path)")
        fflush(stdout)
        exit(0)
    }

    /// `PEEKPACK_RENDER_ONBOARDING=1` draws every onboarding page, light and dark, into offscreen windows that
    /// are never shown (no focus taken, nothing on screen), writes PNGs to `…/Data/tmp/onboarding` and quits.
    @MainActor
    static func renderOnboardingIfRequested() {
        guard ProcessInfo.processInfo.environment["PEEKPACK_RENDER_ONBOARDING"] != nil else { return }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("onboarding")
        try? FileManager.default.removeItem(at: out)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let pages = Onboarding.pages()
        var count = 0
        for (index, page) in pages.enumerated() {
            for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let flow = OnboardingFlow(pages: pages, startAt: index)
                let host = NSHostingView(rootView: MaclovingOnboardingView(flow: flow, style: Onboarding.style))
                let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 500), styleMask: [.borderless], backing: .buffered, defer: true)
                window.appearance = NSAppearance(named: appearance)
                window.contentView = host
                host.frame = NSRect(x: 0, y: 0, width: 600, height: 500)
                RunLoop.main.run(until: Date().addingTimeInterval(1.2))
                host.layoutSubtreeIfNeeded()
                guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                host.cacheDisplay(in: host.bounds, to: rep)
                let file = String(format: "%02d-%@-%@.png", index + 1, page.id, name)
                try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent(file))
                count += 1
            }
        }
        print("Rendered \(count) onboarding pages to \(out.path)")
        fflush(stdout)
        exit(0)
    }

    /// `PEEKPACK_RENDER_MAIN=1` draws the main window's Specimens, Setting and Proof (of the bundled Swift
    /// sample) in light and dark, into offscreen windows that are never shown, writes PNGs to
    /// `…/Data/tmp/main` and quits. Used for listing screenshots without touching the screen.
    @MainActor
    static func renderMainIfRequested() {
        guard ProcessInfo.processInfo.environment["PEEKPACK_RENDER_MAIN"] != nil else { return }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("main")
        try? FileManager.default.removeItem(at: out)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let macloving = Macloving(appSlug: "peekpack")
        let size = NSSize(width: 1280, height: 840)
        var count = 0
        for section in [Section.specimens, .setting, .proof] {
            for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let model = AppModel()
                model.section = section
                if section == .proof, let sample = AppModel.sample(for: .sourceCode) { model.proofURL = sample }
                let host = NSHostingView(rootView: MainView().environment(model).environmentObject(macloving))
                let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: true)
                window.appearance = NSAppearance(named: appearance)
                window.contentView = host
                host.frame = NSRect(origin: .zero, size: size)
                RunLoop.main.run(until: Date().addingTimeInterval(1.5))
                host.layoutSubtreeIfNeeded()
                guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("main-\(section.rawValue)-\(name).png"))
                count += 1
            }
        }
        print("Rendered \(count) main window pages to \(out.path)")
        fflush(stdout)
        exit(0)
    }

    static var configuration: String {
        #if DEBUG
        "Debug"
        #else
        "Release"
        #endif
    }

    /// Physical footprint, the number Activity Monitor and the memory limit use.
    static func footprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    static func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
        if let match = view as? T { return match }
        for sub in view.subviews { if let found = find(type, in: sub) { return found } }
        return nil
    }
}
