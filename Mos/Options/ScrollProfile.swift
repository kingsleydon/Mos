//
//  ScrollProfile.swift
//  Mos
//  按设定项继承的滚动配置层 (例外应用 / 例外设备): 默认完整继承, 可单独覆盖其中的设定项
//

import Cocoa

/// 滚动配置的字段与默认值 (唯一定义处). OPTIONS_SCROLL_DEFAULT 以它为存储, 热路径直接按值读取
struct ScrollValues: Equatable, Codable {
    var smooth = true
    var reverse = true
    var reverseVertical = true
    var reverseHorizontal = true
    var dash: ScrollHotkey? = ScrollHotkey(type: .keyboard, code: KeyCode.optionL)
    var toggle: ScrollHotkey? = ScrollHotkey(type: .keyboard, code: KeyCode.shiftL)
    var block: ScrollHotkey? = ScrollHotkey(type: .keyboard, code: KeyCode.commandL)
    var step = 33.6
    var speed = 2.70
    var duration = 4.35
    var deadZone = 1.00
    var smoothSimTrackpad = false
    var smoothVertical = true
    var smoothHorizontal = true

    var durationTransition: Double {
        return OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: duration)
    }

    // 生效开关: 平滑受禁用键 (block) 压制; 轴向开关受总开关约束.
    // 覆盖层的值完全来自该层, 不受全局开关联动 (见 #1011)
    func isSmooth(_ block: Bool) -> Bool { return smooth && !block }
    func isSmoothVertical(_ block: Bool) -> Bool { return isSmooth(block) && smoothVertical }
    func isSmoothHorizontal(_ block: Bool) -> Bool { return isSmooth(block) && smoothHorizontal }
    var isReverseVertical: Bool { return reverse && reverseVertical }
    var isReverseHorizontal: Bool { return reverse && reverseHorizontal }

    /// 界面可见的值: 数值按显示精度 (两位小数) 取整
    var visible: ScrollValues {
        var values = self
        values.step = ScrollValues.displayRounded(step)
        values.speed = ScrollValues.displayRounded(speed)
        values.duration = ScrollValues.displayRounded(duration)
        return values
    }

    private static func displayRounded(_ value: Double) -> Double {
        return (value * 100).rounded() / 100
    }
}

/// 可单独继承/覆盖的滚动设定项, 与偏好面板中的行一一对应
enum ScrollSetting: String, CaseIterable, Codable {
    case smooth, reverse, dash, toggle, block, step, speed, duration

    /// 设备只能覆盖与物理滚轮相关的设定; 热键不随设备区分
    static let deviceSupported: Set<ScrollSetting> = [.smooth, .reverse, .step, .speed, .duration]

    /// OPTIONS_SCROLL_DEFAULT 字段所属的设定项 (deadZone 等不可按层覆盖的字段返回 nil)
    static func owning(field: String) -> ScrollSetting? {
        switch field {
        case "smooth", "smoothVertical", "smoothHorizontal", "smoothSimTrackpad": return .smooth
        case "reverse", "reverseVertical", "reverseHorizontal": return .reverse
        case "dash": return .dash
        case "toggle": return .toggle
        case "block": return .block
        case "step": return .step
        case "speed": return .speed
        case "duration": return .duration
        default: return nil
        }
    }

    /// 把 source 中属于本设定项的字段合并到 target
    func merge(from source: ScrollValues, into target: inout ScrollValues) {
        switch self {
        case .smooth:
            target.smooth = source.smooth
            target.smoothVertical = source.smoothVertical
            target.smoothHorizontal = source.smoothHorizontal
            target.smoothSimTrackpad = source.smoothSimTrackpad
        case .reverse:
            target.reverse = source.reverse
            target.reverseVertical = source.reverseVertical
            target.reverseHorizontal = source.reverseHorizontal
        case .dash:
            target.dash = source.dash
        case .toggle:
            target.toggle = source.toggle
        case .block:
            target.block = source.block
        case .step:
            target.step = source.step
        case .speed:
            target.speed = source.speed
        case .duration:
            target.duration = source.duration
        }
    }

    /// 把 source 中属于本设定项的字段写入 target 容器 (触发持久化)
    func copy(from source: ScrollValues, to target: OPTIONS_SCROLL_DEFAULT) {
        var values = target.values
        merge(from: source, into: &values)
        target.apply(values)
    }

    var localizedName: String {
        switch self {
        case .smooth: return NSLocalizedString("scrollSettingNameSmooth", comment: "")
        case .reverse: return NSLocalizedString("scrollSettingNameReverse", comment: "")
        case .dash: return NSLocalizedString("scrollSettingNameDash", comment: "")
        case .toggle: return NSLocalizedString("scrollSettingNameToggle", comment: "")
        case .block: return NSLocalizedString("scrollSettingNameBlock", comment: "")
        case .step: return NSLocalizedString("scrollSettingNameStep", comment: "")
        case .speed: return NSLocalizedString("scrollSettingNameSpeed", comment: "")
        case .duration: return NSLocalizedString("scrollSettingNameDuration", comment: "")
        }
    }
}

/// 覆盖层: 未覆盖的设定项沿用下层 (全局) 配置
protocol ScrollProfile: AnyObject {
    var scroll: OPTIONS_SCROLL_DEFAULT { get set }
    var overrides: Set<ScrollSetting> { get set }
    var supportedSettings: Set<ScrollSetting> { get }
    /// 在此应用 / 设备上关闭 Mos; 停用时 overrides 作为草稿保留, 界面只读
    var disabled: Bool { get set }
    /// 当前生效的覆盖项: 停用时为空
    var activeOverrides: Set<ScrollSetting> { get }
}

extension ScrollProfile {
    func isOverridden(_ setting: ScrollSetting) -> Bool {
        return overrides.contains(setting)
    }

    /// 本层与全局合并后的生效值 (仅本层, 不含其他覆盖层)
    func effectiveValues() -> ScrollValues {
        var values = Options.shared.scroll.values
        ScrollPolicyResolver.merge(self, into: &values)
        return values
    }

    /// 当前生效的热键覆盖 (未覆盖的热键沿用全局, 由全局部分负责)
    var overriddenHotkeys: [ScrollHotkey] {
        let active = activeOverrides
        return [(ScrollSetting.dash, scroll.dash), (.toggle, scroll.toggle), (.block, scroll.block)]
            .compactMap { active.contains($0.0) ? $0.1 : nil }
    }

    /// 开始覆盖指定设定项: 先把当前生效值物化到本层, 再标记为覆盖
    func beginOverriding(_ settings: Set<ScrollSetting>) {
        let pending = settings.intersection(supportedSettings).subtracting(overrides)
        guard !pending.isEmpty else { return }
        let effective = effectiveValues()
        for setting in pending {
            setting.copy(from: effective, to: scroll)
        }
        overrides.formUnion(pending)
    }

    /// 停止覆盖, 回到继承
    func inherit(_ settings: Set<ScrollSetting>) {
        let remaining = overrides.subtracting(settings)
        if remaining != overrides { overrides = remaining }
    }

    /// 已覆盖且当前与全局不同 (按界面显示精度) 的设定项; 界面只把这些标为 "已覆盖"
    func differingSettings() -> Set<ScrollSetting> {
        let globalValues = Options.shared.scroll.values.visible
        let effective = effectiveValues().visible
        return overrides.filter { setting in
            var candidate = globalValues
            setting.merge(from: effective, into: &candidate)
            return candidate != globalValues
        }
    }

    /// 用户把设定改回与全局一致时恢复继承.
    /// 只在编辑时调用: 全局之后变化导致的 "恰好一致" 不应取消用户的覆盖
    func inheritSettingsMatchingGlobal(_ settings: Set<ScrollSetting>) {
        inherit(settings.intersection(overrides).subtracting(differingSettings()))
    }
}

/// 解析顺序: 全局 → 例外应用 → 例外设备 (后者优先, 均按设定项合并)
enum ScrollPolicyResolver {

    /// 把覆盖层的覆盖项合并到 values (热路径: 不分配)
    static func merge(_ layer: ScrollProfile?, into values: inout ScrollValues) {
        guard let layer = layer, !layer.overrides.isEmpty else { return }
        let layerValues = layer.scroll.values
        for setting in layer.overrides {
            setting.merge(from: layerValues, into: &values)
        }
    }

    /// 生效配置 (不判断 isActive)
    static func resolve(application: Application?, device: ScrollDevice?) -> ScrollValues {
        var values = Options.shared.scroll.values
        merge(application, into: &values)
        merge(device, into: &values)
        return values
    }

    /// Mos 是否处理该滚动事件. 应用与设备需各自通过:
    /// - 应用: 未列出时取决于应用白名单; 列出时取决于 scrollMode 与白名单成员 (见 Application.appliesScroll)
    /// - 设备: 未列出时取决于设备白名单; 列出时取决于是否停用
    static func isActive(application: Application?, device: ScrollDevice?) -> Bool {
        let applicationAllowlist = Options.shared.application.allowlist
        let applicationActive = application?.appliesScroll(allowlistEnabled: applicationAllowlist) ?? !applicationAllowlist
        return applicationActive && isDeviceActive(device, deviceAllowlist: Options.shared.device.allowlist)
    }

    static func isDeviceActive(_ device: ScrollDevice?, deviceAllowlist: Bool) -> Bool {
        return device.map { !$0.disabled } ?? !deviceAllowlist
    }
}
