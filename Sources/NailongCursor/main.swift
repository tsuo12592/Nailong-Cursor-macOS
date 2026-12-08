import AppKit
import Foundation

func runSelfCheck() -> Int32 {
    print("== Nailong Cursor macOS Self-Check ==")
    print("CoreGraphics private bridge available: \(CGSBridge.shared.isAvailable)")
    print("Main CGS Connection ID: \(CGSBridge.shared.connectionID)")

    let engine = CursorEngine()
    guard let dir = engine.resolveCursorsDirectory() else {
        fputs("ERROR: Cursors directory not found.\n", stderr)
        return 1
    }
    print("Cursors directory: \(dir.path)")

    do {
        let loaded = try engine.loadAssets()
        print("Loaded unique cursor files: \(loaded)")
    } catch {
        fputs("ERROR: Failed to load cursor assets: \(error.localizedDescription)\n", stderr)
        return 1
    }

    print("Mapped macOS cursor identifiers: \(CursorMapping.allEntries.count)")
    for preset in CursorSizePreset.allCases {
        guard let arrowURL = Optional(dir.appendingPathComponent("Arrow.cur")),
              let waitURL = Optional(dir.appendingPathComponent("Wait.ani")),
              let appStartURL = Optional(dir.appendingPathComponent("AppStarting.ani")),
              let arrow = try? WindowsCursorParser.parse(url: arrowURL),
              let wait = try? WindowsCursorParser.parse(url: waitURL),
              let appStart = try? WindowsCursorParser.parse(url: appStartURL)
        else {
            fputs("ERROR: Failed parsing core assets.\n", stderr)
            return 1
        }
        let aReps = arrow.buildRepresentations(logicalSize: preset.points)
        let wReps = wait.buildRepresentations(logicalSize: preset.points)
        let sReps = appStart.buildRepresentations(logicalSize: preset.points)
        let aDims = aReps.map { "\($0.width)x\($0.height)" }.joined(separator: ", ")
        let wDims = wReps.map { "\($0.width)x\($0.height)" }.joined(separator: ", ")
        let sDims = sReps.map { "\($0.width)x\($0.height)" }.joined(separator: ", ")
        print("  Preset \(preset.rawValue)pt -> Arrow[\(aDims)] hot=\(arrow.hotSpot(forLogicalSize: preset.points)) | Wait(\(wait.frames.count)f @ \(String(format: "%.3fs", wait.frameDuration)))[\(wDims)] | AppStarting(\(appStart.frames.count)f @ \(String(format: "%.3fs", appStart.frameDuration)))[\(sDims)]")
    }

    print("Accessibility custom pointer colors active: \(engine.hasCustomAccessibilityPointerColors())")
    print("Self-check PASSED.")
    return 0
}

if CommandLine.arguments.contains("--check") {
    exit(runSelfCheck())
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
