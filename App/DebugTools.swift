import AppKit
import MaclovingOnboarding
import PeekPackKit
import SwiftUI

/// Debug-only helpers driven by launch arguments. They draw PeekPack's own windows offscreen
/// (no mouse or keyboard involved) and never touch a person's files.
///
///   --snapshots <dir>   writes every section, light and dark, at the smallest and a normal size,
///                       the onboarding pages, and a proof of each fixture, then quits.
///   --proof <file>      opens a file in Proof.
@MainActor
enum DebugTools {
    static func runIfRequested(model: AppModel) async {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--proof"), i + 1 < args.count {
            model.proof(URL(fileURLWithPath: args[i + 1]))
        }
        guard let i = args.firstIndex(of: "--snapshots"), i + 1 < args.count else { return }
        let dir = URL(fileURLWithPath: args[i + 1])
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? await Task.sleep(for: .milliseconds(600))
        // The main window, not the onboarding window that opens on first launch.
        MaclovingOnboardingCloser.closeAll(except: "PeekPack")
        guard let window = NSApp.windows.first(where: { $0.title == "PeekPack" && $0.isVisible })
            ?? NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) else { return }
        let sizes: [(String, NSSize)] = [("normal", NSSize(width: 1180, height: 800)), ("small", NSSize(width: PP.Layout.minWindowWidth, height: PP.Layout.minWindowHeight))]
        let proofs = ProcessInfo.processInfo.environment["PEEKPACK_PROOF_FILES"]?.split(separator: ":").map(String.init) ?? []
        for (appearanceName, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            window.appearance = NSAppearance(named: appearance)
            NSApp.appearance = NSAppearance(named: appearance)
            for (sizeName, size) in sizes {
                window.setContentSize(size)
                for section in Section.allCases {
                    model.section = section
                    if section == .proof { model.proofURL = nil }
                    try? await Task.sleep(for: .milliseconds(900))
                    capture(window, to: dir.appendingPathComponent("main-\(section.rawValue)-\(sizeName)-\(appearanceName).png"))
                }
            }
            window.setContentSize(NSSize(width: 1180, height: 800))
            for path in proofs {
                model.proof(URL(fileURLWithPath: path))
                try? await Task.sleep(for: .milliseconds(1200))
                let name = (path as NSString).lastPathComponent.replacingOccurrences(of: ".", with: "_")
                capture(window, to: dir.appendingPathComponent("proof-\(name)-\(appearanceName).png"))
            }
        }
        NSApp.appearance = nil
        window.appearance = nil
        _ = try? MaclovingOnboarding.writeSnapshots(style: Onboarding.style, to: dir.appendingPathComponent("onboarding"), pages: Onboarding.pages)
        NSApp.terminate(nil)
        #endif
    }

    static func capture(_ window: NSWindow, to url: URL) {
        guard let view = window.contentView?.superview ?? window.contentView else { return }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}

/// Closes stray windows (the first-run onboarding) before the main window is captured.
@MainActor
enum MaclovingOnboardingCloser {
    static func closeAll(except title: String) {
        for window in NSApp.windows where window.isVisible && window.title != title && window.styleMask.contains(.titled) {
            window.orderOut(nil)
        }
    }
}
