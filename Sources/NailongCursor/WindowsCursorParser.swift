import CoreGraphics
import Foundation
import ImageIO

enum CursorParseError: Error, LocalizedError {
    case fileReadFailed(URL)
    case invalidFormat(String)
    case emptyCursor(String)

    var errorDescription: String? {
        switch self {
        case .fileReadFailed(let url):
            return "无法读取光标文件：\(url.lastPathComponent)"
        case .invalidFormat(let detail):
            return "光标文件格式无效：\(detail)"
        case .emptyCursor(let name):
            return "光标文件不包含有效图像帧：\(name)"
        }
    }
}

struct CursorVariant {
    let width: Int
    let height: Int
    let hotSpotX: Int
    let hotSpotY: Int
    let image: CGImage
}

struct CursorFrame {
    /// Sorted ascending by width.
    let variants: [CursorVariant]

    var largestVariant: CursorVariant {
        variants.last!
    }

    /// Normalized hotspot in [0, 1] using the highest-resolution variant for sub-pixel accuracy.
    var normalizedHotSpot: CGPoint {
        let best = largestVariant
        let nx = best.width > 0 ? CGFloat(best.hotSpotX) / CGFloat(best.width) : 0
        let ny = best.height > 0 ? CGFloat(best.hotSpotY) / CGFloat(best.height) : 0
        return CGPoint(x: nx, y: ny)
    }

    /// Returns a crisp RGBA premultiplied CGImage at the requested pixel dimension.
    func renderedImage(pixelSize: Int) -> CGImage? {
        if let exact = variants.first(where: { $0.width == pixelSize && $0.height == pixelSize }) {
            return exact.image
        }
        // Prefer the smallest variant >= target pixelSize for clean downsampling; fallback to largest.
        let source = variants.first(where: { $0.width >= pixelSize }) ?? largestVariant
        return WindowsCursorParser.resample(source.image, width: pixelSize, height: pixelSize)
    }
}

struct ParsedCursorAsset {
    let name: String
    let frames: [CursorFrame]
    let frameDuration: Double

    var isAnimated: Bool {
        frames.count > 1
    }

    func hotSpot(forLogicalSize size: CGFloat) -> CGPoint {
        guard let first = frames.first else { return .zero }
        let norm = first.normalizedHotSpot
        let maxCoord = max(0, size - 1)
        let hx = min(max(0, round(norm.x * size)), maxCoord)
        let hy = min(max(0, round(norm.y * size)), maxCoord)
        return CGPoint(x: hx, y: hy)
    }

    /// Builds multi-scale CGImage representations ready for CGSRegisterCursorWithImages.
    /// For animated cursors, each representation is a vertical sprite sheet (frame 0 on top).
    func buildRepresentations(logicalSize: CGFloat) -> [CGImage] {
        guard !frames.isEmpty else { return [] }
        let basePx = max(16, Int(round(logicalSize)))

        if !isAnimated {
            let frame = frames[0]
            let maxNative = frame.largestVariant.width
            var scales: [Int] = [1, 2]
            for candidate in [4, 5, 6, 8] {
                if basePx * candidate <= maxNative {
                    scales.append(candidate)
                }
            }
            // Deduplicate and preserve ascending order.
            var uniqueScales: [Int] = []
            for s in scales where !uniqueScales.contains(s) {
                uniqueScales.append(s)
            }
            return uniqueScales.compactMap { frame.renderedImage(pixelSize: basePx * $0) }
        } else {
            // Animated cursors: vertical sprite sheets at 1x, 2x (and 4x for <= 16-frame loops like Wait.ani).
            let scales = frames.count <= 16 ? [1, 2, 4] : [1, 2]
            return scales.compactMap { scale -> CGImage? in
                let px = basePx * scale
                let totalHeight = px * frames.count
                guard let ctx = WindowsCursorParser.makeRGBAContext(width: px, height: totalHeight) else {
                    return nil
                }
                for (index, frame) in frames.enumerated() {
                    guard let img = frame.renderedImage(pixelSize: px) else { continue }
                    // CoreGraphics origin (0, 0) is bottom-left; frame 0 sits at the top of the sprite sheet.
                    let y = CGFloat((frames.count - 1 - index) * px)
                    ctx.draw(img, in: CGRect(x: 0, y: y, width: CGFloat(px), height: CGFloat(px)))
                }
                return ctx.makeImage()
            }
        }
    }
}

/// Pure Swift parser for Windows `.cur` (static) and `.ani` (RIFF animated) cursor files.
enum WindowsCursorParser {
    /// macOS WindowServer rejects CGSRegisterCursorWithImages calls with more than 24 animation frames.
    static let maxWindowServerFrames = 24

    private static let sRGBColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private static let rgbaBitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)

    static func parse(url: URL) throws -> ParsedCursorAsset {
        guard let data = try? Data(contentsOf: url) else {
            throw CursorParseError.fileReadFailed(url)
        }
        let ext = url.pathExtension.lowercased()
        let baseName = url.deletingPathExtension().lastPathComponent
        if ext == "ani" {
            return try parseANI(data: data, name: baseName)
        } else {
            let frame = try parseCUR(data: data, name: baseName)
            return ParsedCursorAsset(name: baseName, frames: [frame], frameDuration: 0)
        }
    }

    static func parseCUR(data: Data, name: String) throws -> CursorFrame {
        guard data.count >= 6 else {
            throw CursorParseError.invalidFormat("\(name): header too short")
        }
        let reserved = readUInt16LE(data, at: 0)
        let type = readUInt16LE(data, at: 2)
        let count = Int(readUInt16LE(data, at: 4))
        guard reserved == 0, (type == 1 || type == 2), count > 0 else {
            throw CursorParseError.invalidFormat("\(name): invalid ICO/CUR header (type=\(type), count=\(count))")
        }
        guard data.count >= 6 + count * 16 else {
            throw CursorParseError.invalidFormat("\(name): directory truncated")
        }

        var variants: [CursorVariant] = []
        variants.reserveCapacity(count)

        for i in 0..<count {
            let entryOffset = 6 + i * 16
            let rawW = Int(data[entryOffset])
            let rawH = Int(data[entryOffset + 1])
            let width = rawW == 0 ? 256 : rawW
            let height = rawH == 0 ? 256 : rawH
            let hotX = Int(readUInt16LE(data, at: entryOffset + 4))
            let hotY = Int(readUInt16LE(data, at: entryOffset + 6))
            let byteSize = Int(readUInt32LE(data, at: entryOffset + 8))
            let imgOffset = Int(readUInt32LE(data, at: entryOffset + 12))

            guard imgOffset >= 0, byteSize > 0, imgOffset + byteSize <= data.count else {
                continue
            }
            let payload = data.subdata(in: imgOffset..<(imgOffset + byteSize))
            if let cgImage = decodeCursorImagePayload(payload, expectedWidth: width, expectedHeight: height) {
                variants.append(CursorVariant(
                    width: cgImage.width,
                    height: cgImage.height,
                    hotSpotX: hotX,
                    hotSpotY: hotY,
                    image: cgImage
                ))
            }
        }

        guard !variants.isEmpty else {
            throw CursorParseError.emptyCursor(name)
        }
        variants.sort { $0.width < $1.width }
        return CursorFrame(variants: variants)
    }

    static func parseANI(data: Data, name: String) throws -> ParsedCursorAsset {
        guard data.count >= 12,
              String(bytes: data[0..<4], encoding: .ascii) == "RIFF",
              String(bytes: data[8..<12], encoding: .ascii) == "ACON"
        else {
            throw CursorParseError.invalidFormat("\(name): not a RIFF ACON file")
        }

        var defaultJiffies: UInt32 = 5
        var rates: [UInt32] = []
        var sequence: [Int] = []
        var rawFrames: [CursorFrame] = []

        var pos = 12
        while pos + 8 <= data.count {
            let chunkID = String(bytes: data[pos..<(pos + 4)], encoding: .ascii) ?? ""
            let chunkSize = Int(readUInt32LE(data, at: pos + 4))
            let bodyStart = pos + 8
            let bodyEnd = min(data.count, bodyStart + chunkSize)
            let body = data.subdata(in: bodyStart..<bodyEnd)

            switch chunkID {
            case "anih":
                if body.count >= 36 {
                    defaultJiffies = readUInt32LE(body, at: 28)
                }
            case "rate":
                let count = body.count / 4
                rates = (0..<count).map { readUInt32LE(body, at: $0 * 4) }
            case "seq ":
                let count = body.count / 4
                sequence = (0..<count).map { Int(readUInt32LE(body, at: $0 * 4)) }
            case "LIST":
                if body.count >= 4, String(bytes: body[0..<4], encoding: .ascii) == "fram" {
                    var subPos = 4
                    while subPos + 8 <= body.count {
                        let subID = String(bytes: body[subPos..<(subPos + 4)], encoding: .ascii) ?? ""
                        let subSize = Int(readUInt32LE(body, at: subPos + 4))
                        let subBodyStart = subPos + 8
                        let subBodyEnd = min(body.count, subBodyStart + subSize)
                        if subID == "icon", subBodyEnd > subBodyStart {
                            let iconData = body.subdata(in: subBodyStart..<subBodyEnd)
                            if let frame = try? parseCUR(data: iconData, name: "\(name)[frame\(rawFrames.count)]") {
                                rawFrames.append(frame)
                            }
                        }
                        subPos += 8 + subSize + (subSize & 1)
                    }
                }
            default:
                break
            }

            pos += 8 + chunkSize + (chunkSize & 1)
        }

        guard !rawFrames.isEmpty else {
            throw CursorParseError.emptyCursor(name)
        }

        let orderedFrames: [CursorFrame]
        if !sequence.isEmpty {
            let mapped = sequence.compactMap { idx -> CursorFrame? in
                guard idx >= 0, idx < rawFrames.count else { return nil }
                return rawFrames[idx]
            }
            orderedFrames = mapped.isEmpty ? rawFrames : mapped
        } else {
            orderedFrames = rawFrames
        }

        let avgJiffies: Double
        if !rates.isEmpty {
            let sum = rates.reduce(0.0) { $0 + Double($1) }
            avgJiffies = sum / Double(rates.count)
        } else {
            avgJiffies = Double(max(1, defaultJiffies))
        }
        // Windows jiffies are 1/60 second.
        var duration = max(1.0 / 60.0, avgJiffies / 60.0)
        var finalFrames = orderedFrames

        // macOS WindowServer caps animated cursors at 24 frames; evenly downsample while preserving loop speed.
        if finalFrames.count > maxWindowServerFrames {
            let origCount = finalFrames.count
            let targetCount = maxWindowServerFrames
            finalFrames = (0..<targetCount).map { i in
                let srcIdx = min(origCount - 1, Int(floor(Double(i) * Double(origCount) / Double(targetCount))))
                return orderedFrames[srcIdx]
            }
            duration = duration * (Double(origCount) / Double(targetCount))
        }

        return ParsedCursorAsset(name: name, frames: finalFrames, frameDuration: duration)
    }

    private static func decodeCursorImagePayload(_ payload: Data, expectedWidth: Int, expectedHeight: Int) -> CGImage? {
        // Check PNG magic header.
        if payload.count >= 8,
           payload[0] == 0x89, payload[1] == 0x50, payload[2] == 0x4E, payload[3] == 0x47
        {
            guard let source = CGImageSourceCreateWithData(payload as CFData, nil),
                  let rawImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else {
                return nil
            }
            return normalizeToSRGBPremultiplied(rawImage)
        }

        // Decode 32-bit uncompressed BGRA DIB (BITMAPINFOHEADER).
        guard payload.count >= 40 else { return nil }
        let headerSize = Int(readUInt32LE(payload, at: 0))
        let bmpWidth = Int(readInt32LE(payload, at: 4))
        let bmpHeightRaw = Int(readInt32LE(payload, at: 8))
        let bitCount = Int(readUInt16LE(payload, at: 14))
        let compression = Int(readUInt32LE(payload, at: 16))

        let width = bmpWidth > 0 ? bmpWidth : expectedWidth
        let isTopDown = bmpHeightRaw < 0
        // ICO DIB headers double biHeight to account for XOR + AND masks.
        let absHeight = abs(bmpHeightRaw)
        let height = absHeight == expectedHeight * 2 ? expectedHeight : (absHeight > 0 ? absHeight / 2 : expectedHeight)

        guard headerSize >= 40, bitCount == 32, compression == 0, width > 0, height > 0 else {
            return nil
        }

        let pixelDataSize = width * height * 4
        guard headerSize + pixelDataSize <= payload.count else {
            return nil
        }

        var rgba = [UInt8](repeating: 0, count: pixelDataSize)
        payload.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            let srcPixels = base.advanced(by: headerSize)

            for y in 0..<height {
                let srcRow = isTopDown ? y : (height - 1 - y)
                let srcRowOffset = srcRow * width * 4
                let dstRowOffset = y * width * 4

                for x in 0..<width {
                    let s = srcRowOffset + x * 4
                    let d = dstRowOffset + x * 4
                    let b = Int(srcPixels[s])
                    let g = Int(srcPixels[s + 1])
                    let r = Int(srcPixels[s + 2])
                    let a = Int(srcPixels[s + 3])

                    if a == 0 {
                        rgba[d] = 0
                        rgba[d + 1] = 0
                        rgba[d + 2] = 0
                        rgba[d + 3] = 0
                    } else if a == 255 {
                        rgba[d] = UInt8(r)
                        rgba[d + 1] = UInt8(g)
                        rgba[d + 2] = UInt8(b)
                        rgba[d + 3] = 255
                    } else {
                        rgba[d] = UInt8((r * a + 127) / 255)
                        rgba[d + 1] = UInt8((g * a + 127) / 255)
                        rgba[d + 2] = UInt8((b * a + 127) / 255)
                        rgba[d + 3] = UInt8(a)
                    }
                }
            }
        }

        let cfData = Data(rgba) as CFData
        guard let provider = CGDataProvider(data: cfData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: sRGBColorSpace,
            bitmapInfo: rgbaBitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    static func makeRGBAContext(width: Int, height: Int) -> CGContext? {
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: sRGBColorSpace,
            bitmapInfo: rgbaBitmapInfo.rawValue
        )
        ctx?.interpolationQuality = .high
        return ctx
    }

    static func normalizeToSRGBPremultiplied(_ image: CGImage) -> CGImage? {
        guard let ctx = makeRGBAContext(width: image.width, height: image.height) else {
            return image
        }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return ctx.makeImage()
    }

    static func resample(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        guard let ctx = makeRGBAContext(width: width, height: height) else {
            return nil
        }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }

    private static func readUInt16LE(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32LE(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }

    private static func readInt32LE(_ data: Data, at offset: Int) -> Int32 {
        Int32(bitPattern: readUInt32LE(data, at: offset))
    }
}
