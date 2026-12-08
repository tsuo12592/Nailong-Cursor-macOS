import AppKit
import CoreGraphics
import Foundation

enum CursorSizePreset: Int, CaseIterable {
    case small = 24
    case standard = 32
    case large = 40
    case extraLarge = 48

    var title: String {
        switch self {
        case .small: return "小 (24pt)"
        case .standard: return "标准 (32pt)"
        case .large: return "大 (40pt)"
        case .extraLarge: return "超大 (48pt)"
        }
    }

    var points: CGFloat {
        CGFloat(rawValue)
    }
}

final class CursorEngine {
    static let sizeDefaultsKey = "NailongCursorSizePreset"

    private let bridge = CGSBridge.shared
    private var parsedAssets: [String: ParsedCursorAsset] = [:]
    private var originalSnapshots: [String: CGSBridge.RegisteredCursorSnapshot] = [:]
    private var initiallyAbsentIdentifiers: Set<String> = []
    private var hasCapturedBackup = false
    private(set) var isApplied = false

    var currentSize: CursorSizePreset {
        didSet {
            UserDefaults.standard.set(currentSize.rawValue, forKey: Self.sizeDefaultsKey)
            if isApplied {
                _ = apply()
            }
        }
    }

    init() {
        let saved = UserDefaults.standard.integer(forKey: Self.sizeDefaultsKey)
        self.currentSize = CursorSizePreset(rawValue: saved) ?? .standard
    }

    /// Locates the `Cursors` directory inside the `.app` bundle or adjacent working directories.
    func resolveCursorsDirectory() -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []

        if let resURL = Bundle.main.resourceURL {
            candidates.append(resURL.appendingPathComponent("Cursors", isDirectory: true))
        }
        let execDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        candidates.append(execDir.appendingPathComponent("Cursors", isDirectory: true))
        candidates.append(execDir.appendingPathComponent("../Resources/Cursors", isDirectory: true))
        candidates.append(URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Cursors", isDirectory: true))

        for url in candidates {
            let standardized = url.standardizedFileURL
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: standardized.path, isDirectory: &isDir), isDir.boolValue {
                return standardized
            }
        }
        return nil
    }

    /// Loads and caches all required `.cur` / `.ani` files.
    @discardableResult
    func loadAssets() throws -> Int {
        guard let dir = resolveCursorsDirectory() else {
            throw CursorParseError.invalidFormat("找不到 Cursors 素材目录")
        }
        let neededFiles = Set(CursorMapping.allEntries.map(\.assetFileName))
        var loaded: [String: ParsedCursorAsset] = [:]
        for fileName in neededFiles.sorted() {
            let url = dir.appendingPathComponent(fileName)
            loaded[fileName] = try WindowsCursorParser.parse(url: url)
        }
        self.parsedAssets = loaded
        return loaded.count
    }

    /// Builds a crisp NSImage of the Nailong arrow cursor for the status bar or About panel.
    func statusBarIconImage(pointSize: CGFloat = 18) -> NSImage? {
        guard let arrow = parsedAssets["Arrow.cur"],
              let frame = arrow.frames.first
        else {
            return nil
        }
        let px = Int(round(pointSize * 2))
        guard let cg = frame.renderedImage(pixelSize: px) else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: pointSize, height: pointSize))
        image.isTemplate = false
        return image
    }

    /// Captures the original system cursors once before any custom cursor is registered.
    private func captureSystemBackupIfNeeded() {
        guard !hasCapturedBackup else { return }
        for entry in CursorMapping.allEntries {
            if let snapshot = bridge.copyRegisteredCursor(identifier: entry.macIdentifier) {
                originalSnapshots[entry.macIdentifier] = snapshot
            } else {
                initiallyAbsentIdentifiers.insert(entry.macIdentifier)
            }
        }
        hasCapturedBackup = true
    }

    /// Applies all Nailong cursors to macOS WindowServer.
    @discardableResult
    func apply() -> (applied: Int, failed: Int) {
        guard bridge.isAvailable else { return (0, CursorMapping.allEntries.count) }
        if parsedAssets.isEmpty {
            _ = try? loadAssets()
        }
        captureSystemBackupIfNeeded()
        bridge.enableBackgroundCursorControl()

        let logicalDim = currentSize.points
        let logicalSize = CGSize(width: logicalDim, height: logicalDim)

        // Pre-build rendered representations per unique asset so shared mappings do no duplicate work.
        var renderedCache: [String: ([CGImage], CGPoint, Int, Double)] = [:]
        for (fileName, asset) in parsedAssets {
            let reps = asset.buildRepresentations(logicalSize: logicalDim)
            let hot = asset.hotSpot(forLogicalSize: logicalDim)
            renderedCache[fileName] = (reps, hot, asset.frames.count, asset.frameDuration)
        }

        var appliedCount = 0
        var failedCount = 0
        for entry in CursorMapping.allEntries {
            guard let (reps, hot, frameCount, duration) = renderedCache[entry.assetFileName], !reps.isEmpty else {
                failedCount += 1
                continue
            }
            let err = bridge.registerCursor(
                identifier: entry.macIdentifier,
                images: reps,
                logicalSize: logicalSize,
                hotSpot: hot,
                frameCount: frameCount,
                frameDuration: duration,
                repeatCount: 0
            )
            if err == .success {
                appliedCount += 1
            } else {
                failedCount += 1
            }
        }

        isApplied = appliedCount > 0
        refreshDisplayedCursor()
        return (appliedCount, failedCount)
    }

    /// Restores the exact original macOS system cursors.
    func restoreSystemDefaults() {
        guard hasCapturedBackup, bridge.isAvailable else {
            isApplied = false
            return
        }
        bridge.enableBackgroundCursorControl()

        for (_, snapshot) in originalSnapshots {
            restoreSnapshot(snapshot)
        }
        for identifier in initiallyAbsentIdentifiers {
            _ = bridge.removeRegisteredCursor(identifier: identifier)
        }

        isApplied = false
        refreshDisplayedCursor()
    }

    private func restoreSnapshot(_ snapshot: CGSBridge.RegisteredCursorSnapshot) {
        let maxFrames = WindowsCursorParser.maxWindowServerFrames
        if snapshot.frameCount <= maxFrames {
            let err = bridge.registerCursor(
                identifier: snapshot.identifier,
                images: snapshot.images,
                logicalSize: snapshot.size,
                hotSpot: snapshot.hotSpot,
                frameCount: snapshot.frameCount,
                frameDuration: snapshot.frameDuration,
                repeatCount: 0
            )
            if err == .success { return }
        }

        // Fallback for >24-frame built-in animations (such as macOS's 30-frame Wait beachball):
        // evenly downsample each vertical sprite sheet to 24 frames while keeping total loop duration identical.
        let origFrames = max(1, snapshot.frameCount)
        let targetFrames = min(origFrames, maxFrames)
        let adjustedDuration = snapshot.frameDuration * (Double(origFrames) / Double(targetFrames))
        let resampledImages = snapshot.images.compactMap { sprite -> CGImage? in
            downsampleVerticalSpriteSheet(sprite, fromFrames: origFrames, toFrames: targetFrames)
        }
        guard !resampledImages.isEmpty else { return }

        let err = bridge.registerCursor(
            identifier: snapshot.identifier,
            images: resampledImages,
            logicalSize: snapshot.size,
            hotSpot: snapshot.hotSpot,
            frameCount: targetFrames,
            frameDuration: adjustedDuration,
            repeatCount: 0
        )
        if err != .success, resampledImages.count > 2 {
            // If an oversized 10x sprite sheet hit IPC limits, retry with crisp 1x + 2x representations.
            _ = bridge.registerCursor(
                identifier: snapshot.identifier,
                images: Array(resampledImages.prefix(2)),
                logicalSize: snapshot.size,
                hotSpot: snapshot.hotSpot,
                frameCount: targetFrames,
                frameDuration: adjustedDuration,
                repeatCount: 0
            )
        }
    }

    private func downsampleVerticalSpriteSheet(_ sprite: CGImage, fromFrames origFrames: Int, toFrames targetFrames: Int) -> CGImage? {
        guard origFrames > 0, targetFrames > 0 else { return nil }
        if origFrames == targetFrames { return sprite }

        let w = sprite.width
        let frameH = sprite.height / origFrames
        guard w > 0, frameH > 0 else { return nil }

        guard let ctx = WindowsCursorParser.makeRGBAContext(width: w, height: frameH * targetFrames) else {
            return nil
        }
        for i in 0..<targetFrames {
            let srcIdx = min(origFrames - 1, Int(floor(Double(i) * Double(origFrames) / Double(targetFrames))))
            // CGImage.cropping uses top-left origin coordinates.
            let cropRect = CGRect(x: 0, y: srcIdx * frameH, width: w, height: frameH)
            guard let slice = sprite.cropping(to: cropRect) else { continue }
            // CGContext.draw uses bottom-left origin coordinates; frame 0 goes at the top.
            let dstY = CGFloat((targetFrames - 1 - i) * frameH)
            ctx.draw(slice, in: CGRect(x: 0, y: dstY, width: CGFloat(w), height: CGFloat(frameH)))
        }
        return ctx.makeImage()
    }

    /// Detects whether macOS Accessibility custom pointer fill/outline colors are active,
    /// which can tint or interfere with custom cursors on macOS Sonoma / Sequoia.
    func hasCustomAccessibilityPointerColors() -> Bool {
        guard let domain = UserDefaults.standard.persistentDomain(forName: "com.apple.universalaccess") else {
            return false
        }
        if let fill = domain["cursorFill"] as? [String: Any], !fill.isEmpty {
            return true
        }
        if let outline = domain["cursorOutline"] as? [String: Any], !outline.isEmpty {
            return true
        }
        return false
    }

    private func refreshDisplayedCursor() {
        DispatchQueue.main.async {
            NSCursor.arrow.set()
        }
    }
}
