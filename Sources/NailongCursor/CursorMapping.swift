import Foundation

/// Full-coverage mapping from macOS WindowServer / HIServices cursor identifiers
/// to the Nailong `.cur` / `.ani` assets in `Cursors/`.
enum CursorMapping {
    struct Entry {
        let macIdentifier: String
        let assetFileName: String
        let description: String
    }

    /// Every replaceable macOS system cursor (explicitly excluding `com.apple.coregraphics.Empty`
    /// so video players and apps can still hide the pointer when needed).
    static let allEntries: [Entry] = [
        // CoreGraphics primary cursors
        Entry(macIdentifier: "com.apple.coregraphics.Arrow", assetFileName: "Arrow.cur", description: "正常选择箭头"),
        Entry(macIdentifier: "com.apple.coregraphics.ArrowCtx", assetFileName: "Arrow.cur", description: "右键菜单箭头"),
        Entry(macIdentifier: "com.apple.coregraphics.IBeam", assetFileName: "IBeam.cur", description: "文本选择"),
        Entry(macIdentifier: "com.apple.coregraphics.IBeamXOR", assetFileName: "IBeam.cur", description: "反色文本选择"),
        Entry(macIdentifier: "com.apple.coregraphics.Alias", assetFileName: "Pin.cur", description: "创建替身"),
        Entry(macIdentifier: "com.apple.coregraphics.Copy", assetFileName: "UpArrow.cur", description: "拖拽复制"),
        Entry(macIdentifier: "com.apple.coregraphics.Move", assetFileName: "SizeAll.cur", description: "移动"),
        Entry(macIdentifier: "com.apple.coregraphics.Wait", assetFileName: "Wait.ani", description: "系统忙碌转圈"),

        // HIServices CoreCursor identifiers (verified on macOS 15)
        Entry(macIdentifier: "com.apple.cursor.2", assetFileName: "Pin.cur", description: "拖拽链接 / 替身"),
        Entry(macIdentifier: "com.apple.cursor.3", assetFileName: "No.cur", description: "禁止操作"),
        Entry(macIdentifier: "com.apple.cursor.4", assetFileName: "AppStarting.ani", description: "后台运行可点击"),
        Entry(macIdentifier: "com.apple.cursor.5", assetFileName: "UpArrow.cur", description: "拖拽复制"),
        Entry(macIdentifier: "com.apple.cursor.11", assetFileName: "SizeAll.cur", description: "闭合抓手（拖动中）"),
        Entry(macIdentifier: "com.apple.cursor.12", assetFileName: "Hand.cur", description: "张开抓手（可拖动）"),
        Entry(macIdentifier: "com.apple.cursor.13", assetFileName: "Hand.cur", description: "链接手型"),
        Entry(macIdentifier: "com.apple.cursor.17", assetFileName: "SizeWE.cur", description: "向左调整"),
        Entry(macIdentifier: "com.apple.cursor.18", assetFileName: "SizeWE.cur", description: "向右调整"),
        Entry(macIdentifier: "com.apple.cursor.19", assetFileName: "SizeWE.cur", description: "水平左右调整"),
        Entry(macIdentifier: "com.apple.cursor.20", assetFileName: "Crosshair.cur", description: "十字精确选择"),
        Entry(macIdentifier: "com.apple.cursor.21", assetFileName: "SizeNS.cur", description: "向上调整"),
        Entry(macIdentifier: "com.apple.cursor.22", assetFileName: "SizeNS.cur", description: "向下调整"),
        Entry(macIdentifier: "com.apple.cursor.23", assetFileName: "SizeNS.cur", description: "垂直上下调整"),
        Entry(macIdentifier: "com.apple.cursor.24", assetFileName: "Arrow.cur", description: "上下文菜单"),
        Entry(macIdentifier: "com.apple.cursor.25", assetFileName: "No.cur", description: "移出消失"),
        Entry(macIdentifier: "com.apple.cursor.26", assetFileName: "IBeam.cur", description: "竖排文本选择"),
        Entry(macIdentifier: "com.apple.cursor.27", assetFileName: "SizeWE.cur", description: "窗口右侧调整"),
        Entry(macIdentifier: "com.apple.cursor.28", assetFileName: "SizeWE.cur", description: "窗口左右调整"),
        Entry(macIdentifier: "com.apple.cursor.29", assetFileName: "SizeNESW.cur", description: "窗口右上角调整"),
        Entry(macIdentifier: "com.apple.cursor.30", assetFileName: "SizeNESW.cur", description: "窗口对角调整 ↗↙"),
        Entry(macIdentifier: "com.apple.cursor.31", assetFileName: "SizeNS.cur", description: "窗口上沿调整"),
        Entry(macIdentifier: "com.apple.cursor.32", assetFileName: "SizeNS.cur", description: "窗口上下调整"),
        Entry(macIdentifier: "com.apple.cursor.33", assetFileName: "SizeNWSE.cur", description: "窗口左上角调整"),
        Entry(macIdentifier: "com.apple.cursor.34", assetFileName: "SizeNWSE.cur", description: "窗口对角调整 ↖↘"),
        Entry(macIdentifier: "com.apple.cursor.35", assetFileName: "SizeNWSE.cur", description: "窗口右下角调整"),
        Entry(macIdentifier: "com.apple.cursor.36", assetFileName: "SizeNS.cur", description: "窗口下沿调整"),
        Entry(macIdentifier: "com.apple.cursor.37", assetFileName: "SizeNESW.cur", description: "窗口左下角调整"),
        Entry(macIdentifier: "com.apple.cursor.38", assetFileName: "SizeWE.cur", description: "窗口左侧调整"),
        Entry(macIdentifier: "com.apple.cursor.39", assetFileName: "SizeAll.cur", description: "移动对象"),
        Entry(macIdentifier: "com.apple.cursor.40", assetFileName: "Help.cur", description: "帮助提示"),
        Entry(macIdentifier: "com.apple.cursor.41", assetFileName: "Crosshair.cur", description: "表格单元格选择"),
        Entry(macIdentifier: "com.apple.cursor.42", assetFileName: "Crosshair.cur", description: "放大镜（放大）"),
        Entry(macIdentifier: "com.apple.cursor.43", assetFileName: "Crosshair.cur", description: "放大镜（缩小）"),
    ]
}
