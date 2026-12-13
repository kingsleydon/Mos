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
class OPTIONS_SCROLL_DEFAULT: Codable {
    var smooth = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var reverse = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var reverseVertical = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var reverseHorizontal = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var dash: ScrollHotkey? = ScrollHotkey(type: .keyboard, code: KeyCode.optionL) {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var toggle: ScrollHotkey? = ScrollHotkey(type: .keyboard, code: KeyCode.shiftL) {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var block: ScrollHotkey? = ScrollHotkey(type: .keyboard, code: KeyCode.commandL) {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var step = 33.6 {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var speed = 2.70 {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var duration = 4.35 {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var durationTransition: Double {
        OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: duration)
    }
    var deadZone = 1.00 {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var smoothSimTrackpad = false {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var smoothVertical = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    var smoothHorizontal = true {
        didSet {Options.shared.markChanged(scrollContainer: self)}
    }
    // Older per-app presets stored their unlocked duration in this Codable field.
    var durationBeforeSimTrackpadLock: Double?

    init() {}

    convenience init(copying other: OPTIONS_SCROLL_DEFAULT) {
        self.init(values: other.values, durationBeforeSimTrackpadLock: other.durationBeforeSimTrackpadLock)
    }

    func clone() -> OPTIONS_SCROLL_DEFAULT {
        return OPTIONS_SCROLL_DEFAULT(copying: self)
    }

    // 从值快照构造 (designated init 内赋值不触发 didSet)
    init(values: ScrollValues, durationBeforeSimTrackpadLock: Double? = nil) {
        self.smooth = values.smooth
        self.reverse = values.reverse
        self.reverseVertical = values.reverseVertical
        self.reverseHorizontal = values.reverseHorizontal
        self.dash = values.dash
        self.toggle = values.toggle
        self.block = values.block
        self.step = values.step
        self.speed = values.speed
        self.duration = values.duration
        self.deadZone = values.deadZone
        self.smoothSimTrackpad = values.smoothSimTrackpad
        self.smoothVertical = values.smoothVertical
        self.smoothHorizontal = values.smoothHorizontal
        self.durationBeforeSimTrackpadLock = durationBeforeSimTrackpadLock
    }

    // 值快照 (滚动热路径使用, 避免引用共享)
    var values: ScrollValues {
        return ScrollValues(
            smooth: smooth, reverse: reverse, reverseVertical: reverseVertical, reverseHorizontal: reverseHorizontal,
            dash: dash, toggle: toggle, block: block,
            step: step, speed: speed, duration: duration, deadZone: deadZone,
            smoothSimTrackpad: smoothSimTrackpad, smoothVertical: smoothVertical, smoothHorizontal: smoothHorizontal
        )
    }

    // 写入值快照; 只赋值变化的字段, 避免无意义的变更通知
    func apply(_ values: ScrollValues) {
        if smooth != values.smooth { smooth = values.smooth }
        if reverse != values.reverse { reverse = values.reverse }
        if reverseVertical != values.reverseVertical { reverseVertical = values.reverseVertical }
        if reverseHorizontal != values.reverseHorizontal { reverseHorizontal = values.reverseHorizontal }
        if dash != values.dash { dash = values.dash }
        if toggle != values.toggle { toggle = values.toggle }
        if block != values.block { block = values.block }
        if step != values.step { step = values.step }
        if speed != values.speed { speed = values.speed }
        if duration != values.duration { duration = values.duration }
        if deadZone != values.deadZone { deadZone = values.deadZone }
        if smoothSimTrackpad != values.smoothSimTrackpad { smoothSimTrackpad = values.smoothSimTrackpad }
        if smoothVertical != values.smoothVertical { smoothVertical = values.smoothVertical }
        if smoothHorizontal != values.smoothHorizontal { smoothHorizontal = values.smoothHorizontal }
    }

    func restoreLegacyTrackpadDuration() {
        guard let savedDuration = durationBeforeSimTrackpadLock else { return }
        duration = savedDuration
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
        return (
            l.smooth == r.smooth &&
            l.reverse == r.reverse &&
            l.reverseVertical == r.reverseVertical &&
            l.reverseHorizontal == r.reverseHorizontal &&
            l.dash == r.dash &&
            l.toggle == r.toggle &&
            l.block == r.block &&
            l.step == r.step &&
            l.speed == r.speed &&
            l.duration == r.duration &&
            l.deadZone == r.deadZone &&
            l.smoothSimTrackpad == r.smoothSimTrackpad &&
            l.smoothVertical == r.smoothVertical &&
            l.smoothHorizontal == r.smoothHorizontal &&
            l.durationBeforeSimTrackpadLock == r.durationBeforeSimTrackpadLock
        )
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
}
