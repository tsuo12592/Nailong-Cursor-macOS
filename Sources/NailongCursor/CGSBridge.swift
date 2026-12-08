import CoreGraphics
import Foundation

/// Safe runtime wrapper around macOS private CoreGraphics cursor registration APIs.
final class CGSBridge {
    static let shared = CGSBridge()

    private typealias CGSMainConnectionIDFunc = @convention(c) () -> UInt32
    private typealias CGSSetConnectionPropertyFunc = @convention(c) (
        UInt32, UInt32, CFString, CFTypeRef
    ) -> CGError
    private typealias CGSCopyRegisteredCursorImagesFunc = @convention(c) (
        UInt32,
        UnsafePointer<CChar>,
        UnsafeMutablePointer<CGSize>,
        UnsafeMutablePointer<CGPoint>,
        UnsafeMutablePointer<Int>,
        UnsafeMutablePointer<Double>,
        UnsafeMutablePointer<Unmanaged<CFArray>?>
    ) -> CGError
    private typealias CGSRegisterCursorWithImagesFunc = @convention(c) (
        UInt32,
        UnsafePointer<CChar>,
        Bool,
        Bool,
        Int,
        CFArray,
        CGSize,
        CGPoint,
        UnsafeMutablePointer<Int32>,
        CGRect,
        CGFloat,
        Int
    ) -> CGError
    private typealias CGSRemoveRegisteredCursorFunc = @convention(c) (
        UInt32,
        UnsafePointer<CChar>,
        Bool
    ) -> CGError

    private let handle: UnsafeMutableRawPointer?
    private let mainConnectionIDFn: CGSMainConnectionIDFunc?
    private let setConnectionPropertyFn: CGSSetConnectionPropertyFunc?
    private let copyRegisteredCursorImagesFn: CGSCopyRegisteredCursorImagesFunc?
    private let registerCursorWithImagesFn: CGSRegisterCursorWithImagesFunc?
    private let removeRegisteredCursorFn: CGSRemoveRegisteredCursorFunc?

    struct RegisteredCursorSnapshot {
        let identifier: String
        let size: CGSize
        let hotSpot: CGPoint
        let frameCount: Int
        let frameDuration: Double
        let images: [CGImage]
    }

    var isAvailable: Bool {
        mainConnectionIDFn != nil && registerCursorWithImagesFn != nil && copyRegisteredCursorImagesFn != nil
    }

    private init() {
        let path = "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics"
        let h = dlopen(path, RTLD_NOW)
        self.handle = h

        func load<T>(_ symbol: String, as type: T.Type) -> T? {
            guard let h = h, let sym = dlsym(h, symbol) else { return nil }
            return unsafeBitCast(sym, to: type)
        }

        self.mainConnectionIDFn = load("CGSMainConnectionID", as: CGSMainConnectionIDFunc.self)
        self.setConnectionPropertyFn = load("CGSSetConnectionProperty", as: CGSSetConnectionPropertyFunc.self)
        self.copyRegisteredCursorImagesFn = load("CGSCopyRegisteredCursorImages", as: CGSCopyRegisteredCursorImagesFunc.self)
        self.registerCursorWithImagesFn = load("CGSRegisterCursorWithImages", as: CGSRegisterCursorWithImagesFunc.self)
        self.removeRegisteredCursorFn = load("CGSRemoveRegisteredCursor", as: CGSRemoveRegisteredCursorFunc.self)

        enableBackgroundCursorControl()
    }

    var connectionID: UInt32 {
        mainConnectionIDFn?() ?? 0
    }

    func enableBackgroundCursorControl() {
        guard let fn = setConnectionPropertyFn else { return }
        let cid = connectionID
        guard cid != 0 else { return }
        _ = fn(cid, cid, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }

    func copyRegisteredCursor(identifier: String) -> RegisteredCursorSnapshot? {
        guard let fn = copyRegisteredCursorImagesFn else { return nil }
        let cid = connectionID
        guard cid != 0 else { return nil }

        var size = CGSize.zero
        var hotSpot = CGPoint.zero
        var frameCount = 0
        var frameDuration = 0.0
        var rawArray: Unmanaged<CFArray>?

        let err = identifier.withCString { cName in
            fn(cid, cName, &size, &hotSpot, &frameCount, &frameDuration, &rawArray)
        }
        guard err == .success, let cfArray = rawArray?.takeRetainedValue() else {
            return nil
        }

        let count = CFArrayGetCount(cfArray)
        var images: [CGImage] = []
        images.reserveCapacity(count)
        for idx in 0..<count {
            if let ptr = CFArrayGetValueAtIndex(cfArray, idx) {
                let img = Unmanaged<CGImage>.fromOpaque(ptr).takeUnretainedValue()
                images.append(img)
            }
        }
        guard !images.isEmpty else { return nil }

        return RegisteredCursorSnapshot(
            identifier: identifier,
            size: size,
            hotSpot: hotSpot,
            frameCount: max(1, frameCount),
            frameDuration: frameDuration,
            images: images
        )
    }

    @discardableResult
    func registerCursor(
        identifier: String,
        images: [CGImage],
        logicalSize: CGSize,
        hotSpot: CGPoint,
        frameCount: Int,
        frameDuration: Double,
        repeatCount: Int = 0
    ) -> CGError {
        guard let fn = registerCursorWithImagesFn else { return .failure }
        let cid = connectionID
        guard cid != 0, !images.isEmpty else { return .illegalArgument }

        let cfArray = images as CFArray
        var seed: Int32 = 0
        let bounds = CGRect(origin: .zero, size: logicalSize)

        return identifier.withCString { cName in
            fn(
                cid,
                cName,
                true,
                true,
                max(1, frameCount),
                cfArray,
                logicalSize,
                hotSpot,
                &seed,
                bounds,
                CGFloat(frameDuration),
                repeatCount
            )
        }
    }

    @discardableResult
    func removeRegisteredCursor(identifier: String) -> CGError {
        guard let fn = removeRegisteredCursorFn else { return .failure }
        let cid = connectionID
        guard cid != 0 else { return .illegalArgument }
        return identifier.withCString { cName in
            fn(cid, cName, true)
        }
    }
}
