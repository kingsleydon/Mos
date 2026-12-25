//
//  Constants.swift
//  Mos
//  常量
//  Created by Caldis on 2019/3/4.
//  Copyright © 2019 Caldis. All rights reserved.
//

import Cocoa

// 动画
struct ANIMATION {
    static let duration = 0.3
}

// 窗口
struct WINDOW_IDENTIFIER {
    static let introductionWindowController = "introductionWindowController"
    static let welcomeWindowController = "welcomeWindowController"
    static let monitorWindowController = "monitorWindowController"
    static let preferencesWindowController = "preferencesWindowController"
}
struct VIEW_IDENTIFIER {
    static let introductionStepOneViewController = "introductionStepOneViewController"
    static let introductionStepTwoViewController = "introductionStepTwoViewController"
    static let introductionStepThreeViewController = "introductionStepThreeViewController"
}

// 视图
struct PANEL_IDENTIFIER {
    static let general = "general"
    static let scrolling = "scrolling"
    static let scrollingWithApplication = "scrollingWithApplication"
    static let buttons = "buttons"
    static let application = "application"
    static let list = [general, scrolling, buttons, application]
}
let PANEL_PADDING = CGFloat(42.0) // 顶部导航栏高度

// 气泡弹窗
struct POPOVER_IDENTIFIER {
    static let statusItemPopoverViewController = "statusItemPopoverViewController"
    static let statusItemMainPanelViewController = "statusItemMainPanelViewController"
}

// 合成事件标记 (用于 eventSourceUserData 字段, 区分 Mos 合成事件与物理事件)
enum MosEventMarker {
    /// ShortcutExecutor.executeCustom 发出的合成键盘/修饰键事件
    static let syntheticCustom: Int64 = 0x4D6F73  // "Mos" ASCII
}

// 事件处理应用
struct SPECIAL_EVENT_SOURCE_APPLICATION {
    static let logitechOptions = "com.logitech.manager.daemon"
}

// 远程桌面应用标识列表（用于检测 VNC 等远程滚动事件）
struct REMOTE_CONTROL_APPLICATION {
    // 可执行文件路径关键字（用于系统守护进程）
    static let executableKeywords = [
        "screensharingd",          // macOS 屏幕共享守护进程
        "ScreensharingAgent",     // macOS 屏幕共享用户会话代理
        "ARDAgent",                // Apple Remote Desktop
    ]
    // Bundle Identifier（用于第三方应用）
    static let bundleIdentifiers = [
        "com.teamviewer.TeamViewer",
        "com.teamviewer.TeamViewerHost",
        "com.anydesk.anydesk",
        "com.parsec.www",
        "com.rustdesk.RustDesk",
        "com.microsoft.rdc.macos",  // Microsoft Remote Desktop
        "com.realvnc.vncviewer",
        "com.tigervnc.vncviewer",
        "com.netease.uuremote",  // UU 远程桌面
    ]
}

/// 默认设置项
// 常规
// 纯数据容器: 系统副作用 (登录项/状态栏图标) 由 GeneralOptionsEffects 订阅 .general 组对账执行,
// 保证非 GUI 进程 (如 CLI 模式) 可安全实例化与赋值
class OPTIONS_GENERAL_DEFAULT {
    // 自启 (不持久化到 UserDefaults, 状态源是系统登录项)
    var autoLaunch = false {
        didSet {Options.shared.markChanged(.general)}
    }
    // 隐藏
    var hideStatusItem = false {
        didSet {Options.shared.markChanged(.general)}
    }
}

// 更新
class OPTIONS_UPDATE_DEFAULT {
    // 启动时自动检查更新
    var checkOnAppStart = false {
        didSet { Options.shared.markChanged(.update) }
    }

    // 包含 beta 版本
    var includingBetaVersion = false {
        didSet { Options.shared.markChanged(.update) }
    }
}

// 按键
class OPTIONS_BUTTONS_DEFAULT: Codable {
    var binding:[ButtonBinding] = [] {
        // 容器被全局/per-app 复用, 由 Options 按引用身份路由归属组
        didSet { Options.shared.markChanged(buttonsContainer: self) }
    }

    init(binding: [ButtonBinding] = []) {
        self.binding = binding
    }

    init(copying other: OPTIONS_BUTTONS_DEFAULT) {
        self.binding = other.binding
    }

    func clone() -> OPTIONS_BUTTONS_DEFAULT {
        return OPTIONS_BUTTONS_DEFAULT(copying: self)
    }
}

// 滚动
// 容器被全局配置与 per-app (Application.scroll) 复用, didSet 经 Options 按引用身份路由归属组
/// 滚动配置容器 (全局 / 例外应用 / 例外设备共用). 唯一存储是 values: 字段与默认值定义在 ScrollValues,
/// 经 dynamic member 读写 (scroll.step / \Options.scroll.step), 每次写入都通知 Options
@dynamicMemberLookup
class OPTIONS_SCROLL_DEFAULT: Codable {
    private(set) var values = ScrollValues() {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    subscript<T>(dynamicMember keyPath: WritableKeyPath<ScrollValues, T>) -> T {
        get { return values[keyPath: keyPath] }
        set { values[keyPath: keyPath] = newValue }
    }
    var durationTransition: Double {
        return values.durationTransition
    }
    // Older per-app presets stored their unlocked duration in this Codable field.
    var durationBeforeSimTrackpadLock: Double?

    init() {}

    // 从值快照构造 (designated init 内赋值不触发 didSet)
    init(values: ScrollValues, durationBeforeSimTrackpadLock: Double? = nil) {
        self.values = values
        self.durationBeforeSimTrackpadLock = durationBeforeSimTrackpadLock
    }

    convenience init(copying other: OPTIONS_SCROLL_DEFAULT) {
        self.init(values: other.values, durationBeforeSimTrackpadLock: other.durationBeforeSimTrackpadLock)
    }

    func clone() -> OPTIONS_SCROLL_DEFAULT {
        return OPTIONS_SCROLL_DEFAULT(copying: self)
    }

    // 写入值快照; 未变化时不发变更通知
    func apply(_ values: ScrollValues) {
        if self.values != values { self.values = values }
    }

    // Codable: 字段平铺在同一层 (与历史格式一致), 外加遗留字段
    private enum CodingKeys: String, CodingKey {
        case durationBeforeSimTrackpadLock
    }
    required init(from decoder: Decoder) throws {
        values = try ScrollValues(from: decoder)
        durationBeforeSimTrackpadLock = try decoder.container(keyedBy: CodingKeys.self)
            .decodeIfPresent(Double.self, forKey: .durationBeforeSimTrackpadLock)
    }
    func encode(to encoder: Encoder) throws {
        try values.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(durationBeforeSimTrackpadLock, forKey: .durationBeforeSimTrackpadLock)
    }

    func restoreLegacyTrackpadDuration() {
        guard let savedDuration = durationBeforeSimTrackpadLock else { return }
        self.duration = savedDuration
        durationBeforeSimTrackpadLock = nil
    }
    // 工具
    static func generateDurationTransition(with duration: Double) -> Double {
        // 上界, 此处需要与界面的 Slider 上界保持同步, 并添加 0.2 的偏移令结果不为 0
        let upperLimit = 5.0 + 0.2
        // 生成数据 (https://www.wolframalpha.com/input/?i=1+-+(sqrt+x%2F5)+%3D+y)
        let val = 1-(duration/upperLimit).squareRoot()
        // 三位小数
        return Double(round(1000 * val)/1000)
    }
}
extension OPTIONS_SCROLL_DEFAULT: Equatable {
    static func == (l: OPTIONS_SCROLL_DEFAULT, r: OPTIONS_SCROLL_DEFAULT) -> Bool {
        return l.values == r.values && l.durationBeforeSimTrackpadLock == r.durationBeforeSimTrackpadLock
    }
}
extension OPTIONS_SCROLL_DEFAULT: CustomReflectable {
    // 对外按字段展示 (CLI 覆盖守门 / 调试打印): ScrollValues 的字段 + 遗留字段
    var customMirror: Mirror {
        let legacy: Mirror.Child = (label: "durationBeforeSimTrackpadLock", value: durationBeforeSimTrackpadLock as Any)
        return Mirror(self, children: Array(Mirror(reflecting: values).children) + [legacy], displayStyle: .class)
    }
}

// 例外应用
class OPTIONS_APPLICATION_DEFAULT {
    var allowlist = false {
        didSet {Options.shared.markChanged(.application)}
    }
    var applications = EnhanceArray<Application>(
        matchKey: "path",
        keyExtractor: { $0.path },
        uniqueKey: true,
        forObserver: {() in Options.shared.markChanged(.application)}
    )
}

// 例外设备
class OPTIONS_DEVICE_DEFAULT {
    var allowlist = false {
        didSet {Options.shared.markChanged(.device)}
    }
    var devices = Options.makeDeviceArray([])
}

// MARK: - Notification Names
extension Notification.Name {
    /// 辅助功能权限在运行时被撤销
    static let mosAccessibilityPermissionLost = Notification.Name("mosAccessibilityPermissionLost")
    /// 外部通道 (CLI/IPC) 修改了 Options, 可见的偏好面板应重新同步
    static let mosOptionsChangedExternally = Notification.Name("mosOptionsChangedExternally")
    /// 诊断采集开关状态发生变化 (GUI 开关 / 自动超时 / CLI 关闭)
    static let mosDiagnosticCaptureStateChanged = Notification.Name("mosDiagnosticCaptureStateChanged")
}
