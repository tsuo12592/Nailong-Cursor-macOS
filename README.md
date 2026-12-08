# 奶龙光标 · Nailong Cursor for macOS

> 全网呼叫奶家人！原汁原味的奶龙鼠标指针，现已原生支持 macOS（Apple Silicon + Intel 通用）。

![Nailong Cursor](preview.png)

## 特性

- **开箱即用，无需 Mousecape，无需关闭 SIP**：纯原生 Swift / AppKit 菜单栏小应用，直接调用 macOS CoreGraphics 底层接口注入指针。
- **全状态极限覆盖（42 项系统指针）**：覆盖正常箭头、文本输入（含竖排）、链接手型、张开/闭合抓手、禁止、帮助、十字精确选择、全方向单/双向窗口缩放、拖拽复制/替身/移动、右键菜单，以及 **忙碌转圈（12 帧动画）** 与 **后台运行（24 帧流畅动画）**。
- **Retina 高分屏清晰锐利**：直接原生解析 `Cursors/` 中的 32–256px 多档高清素材，自动生成多倍帧，配合系统「辅助功能 → 指针大小」放大也不发虚。
- **灵活易用**：
  - 菜单栏小奶龙图标：一键暂停/恢复、立即刷新、切换尺寸（`小 24pt` / `标准 32pt` / `大 40pt` / `超大 48pt`）、开关开机自动启动。
  - 自动监听系统休眠唤醒、锁屏切回、外接显示器插拔与缩放变化，自动重新生效不掉线。
  - 退出应用自动无损恢复 macOS 系统默认指针。
- **系统要求**：macOS 12.0 (Monterey) 及以上，支持 Apple Silicon (M1–M4) 与 Intel Mac。

---

## 下载与安装

### 方式一：直接下载安装包（推荐）

1. 前往本仓库右侧的 **Releases** 页面，下载最新的 `Nailong-Cursor-v*-macOS-Universal.dmg`（或 `.zip`）。
2. 双击 `.dmg`，将 **Nailong Cursor.app** 拖入 **Applications（应用程序）** 文件夹。
3. **首次打开说明（因个人开源项目未购买 Apple 开发者公证签名）**：
   如果首次打开时 macOS 提示「无法验证开发者」或「已损坏，无法打开」，打开「终端」执行一次去除下载隔离属性的命令即可正常打开：
   ```bash
   xattr -cr "/Applications/Nailong Cursor.app"
   ```
   然后双击打开 **Nailong Cursor**，屏幕右上角菜单栏会出现小奶龙图标，光标立即生效。

### 方式二：本机源码一键编译（无需去隔离）

确保已安装 Xcode Command Line Tools（`xcode-select --install`），在终端执行：

```bash
git clone https://github.com/tsuo12592/Nailong-Cursor-macOS.git
cd Nailong-Cursor-macOS
./scripts/build.sh --install
open "/Applications/Nailong Cursor.app"
```

如需同时打包 `.dmg` 和 `.zip` 分发包：

```bash
./scripts/build.sh --all
```

产物会输出到 `dist/` 目录。

---

## 常见问题

### 1. 光标颜色发灰、反色，或没有生效？
macOS Sonoma / Sequoia 上，如果在系统设置里修改过指针轮廓/填充颜色，会与自定义光标渲染冲突：
前往 **系统设置 → 辅助功能 → 显示 → 指针**，点击 **「重设颜色」**，然后在菜单栏点击 **「立即刷新光标」** 即可恢复正常。

### 2. 如何恢复 macOS 默认鼠标指针？
点击屏幕右上角菜单栏中的奶龙图标 → 选择 **「暂停奶龙光标」** 或 **「恢复默认并退出」**，系统指针会立刻还原。

### 3. 如何替换成自己改的 `.cur` / `.ani` 素材？
直接替换仓库内 `Cursors/` 目录下的同名文件，重新运行 `./scripts/build.sh --install` 即可自动生效。

### 4. 如何通过 GitHub Actions 自动发版？
推送一个 `v` 开头的版本标签即可自动在 GitHub Actions 中构建 Universal `.dmg` 和 `.zip` 并发布到 Releases：
```bash
git tag v1.0.0
git push origin v1.0.0
```

---

## 目录结构

```text
.
├── Cursors/                     # 17 套奶龙 .cur / .ani 高清素材（唯一素材源）
├── Sources/NailongCursor/       # 原生 Swift 菜单栏 App 源码
│   ├── CGSBridge.swift          # CoreGraphics 私有光标接口封装
│   ├── WindowsCursorParser.swift# .cur / .ani 二进制与多帧动画解析器
│   ├── CursorMapping.swift      # macOS 42 项系统光标全覆盖映射表
│   ├── CursorEngine.swift       # 光标加载、备份、注入与还原引擎
│   ├── LoginItemManager.swift   # LaunchAgent 开机自启管理
│   ├── AppDelegate.swift        # 菜单栏交互与系统唤醒/切屏监听
│   └── main.swift               # 应用入口与 --check 自检模式
├── scripts/
│   ├── build.sh                 # Universal 二进制编译与 DMG/ZIP 打包脚本
│   └── make_icon.py             # 从 Arrow.cur 自动生成 AppIcon.icns
├── .github/workflows/
│   └── release.yml              # GitHub Actions 自动构建发版工作流
├── preview.png
└── LICENSE
```

---

## 致谢与许可

- 原 Windows 版奶龙光标素材与创意来自 [waverlose/NAIWA-cursors](https://github.com/waverlose/NAIWA-cursors)。
- 本项目遵循 **MIT License**，详见 [LICENSE](LICENSE)。
