//
//  ScrollDevice.swift
//  Mos
//  例外设备: 按 VendorID/ProductID 识别的鼠标, 可停用 Mos 或覆盖部分滚动设定
//

import Cocoa

/// 设备可覆盖的滚动设定项 (只含与物理滚轮相关的设定; 热键不随设备区分).
/// 未覆盖的设定项沿用该事件目标应用的生效配置 (全局或应用自定义).
enum DeviceScrollSetting: String, CaseIterable, Codable {
    case smooth, reverse, step, speed, duration

    /// 把 source 中属于本设定项的字段合并到 target
    func merge(from source: ResolvedScrollOptions, into target: inout ResolvedScrollOptions) {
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
        case .step:
            target.step = source.step
        case .speed:
            target.speed = source.speed
        case .duration:
            target.duration = source.duration
        }
    }
}

/// 一次滚动事件的生效滚动配置 (值快照, 不触发持久化)
struct ResolvedScrollOptions: Equatable {
    var smooth: Bool
    var smoothVertical: Bool
    var smoothHorizontal: Bool
    var smoothSimTrackpad: Bool
    var reverse: Bool
    var reverseVertical: Bool
    var reverseHorizontal: Bool
    var step: Double
    var speed: Double
    var duration: Double

    init(_ scroll: OPTIONS_SCROLL_DEFAULT) {
        smooth = scroll.smooth
        smoothVertical = scroll.smoothVertical
        smoothHorizontal = scroll.smoothHorizontal
        smoothSimTrackpad = scroll.smoothSimTrackpad
        reverse = scroll.reverse
        reverseVertical = scroll.reverseVertical
        reverseHorizontal = scroll.reverseHorizontal
        step = scroll.step
        speed = scroll.speed
        duration = scroll.duration
    }

    var durationTransition: Double {
        return OPTIONS_SCROLL_DEFAULT.generateDurationTransition(with: duration)
    }

    func isSmooth(_ block: Bool) -> Bool { return smooth && !block }
    func isSmoothVertical(_ block: Bool) -> Bool { return isSmooth(block) && smoothVertical }
    func isSmoothHorizontal(_ block: Bool) -> Bool { return isSmooth(block) && smoothHorizontal }
    var isReverseVertical: Bool { return reverse && reverseVertical }
    var isReverseHorizontal: Bool { return reverse && reverseHorizontal }

    /// 界面可见的值: 数值按显示精度 (两位小数) 取整
    var visible: ResolvedScrollOptions {
        var values = self
        values.step = (step * 100).rounded() / 100
        values.speed = (speed * 100).rounded() / 100
        values.duration = (duration * 100).rounded() / 100
        return values
    }
}

class ScrollDevice: Codable, Equatable {

    // 身份: 同型号 (VendorID/ProductID 相同) 的设备共用一条配置
    let vendorID: UInt16
    let productID: UInt16
    var identity: String { return ScrollDevice.identity(vendorID: vendorID, productID: productID) }
    var profileKey: DeviceProfileKey { return DeviceProfileKey(vendorId: vendorID, productId: productID) }
    // IORegistry 中的产品名
    var name: String
    // 配置: 自定义名称
    var displayName: String? = "" {
        didSet { Options.shared.markChanged(.device) }
    }
    // 配置: 在该设备上停用 Mos (滚动原样放行, 按键不经过 Mos)
    var disabled = false {
        didSet { Options.shared.markChanged(.device) }
    }
    // 配置: 已覆盖的设定项
    var overrides: Set<DeviceScrollSetting> = [] {
        didSet { Options.shared.markChanged(.device) }
    }
    // 配置: 覆盖值 (只读取 overrides 中的设定项)
    var scroll = OPTIONS_SCROLL_DEFAULT() {
        didSet { Options.shared.markChanged(.device) }
    }

    init(vendorID: UInt16, productID: UInt16, name: String) {
        self.vendorID = vendorID
        self.productID = productID
        self.name = name
    }
    convenience init(info: PointingDeviceInfo) {
        self.init(vendorID: info.vendorID, productID: info.productID, name: info.name)
    }

    static func identity(vendorID: UInt16, productID: UInt16) -> String {
        return String(format: "%04x:%04x", vendorID, productID)
    }

    static func == (a: ScrollDevice, b: ScrollDevice) -> Bool {
        return a.identity == b.identity
    }

    // Codable
    private enum CodingKeys: String, CodingKey {
        case vendorID, productID, name, displayName, disabled, overrides, scroll
    }
    required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        vendorID = try container.decode(UInt16.self, forKey: .vendorID)
        productID = try container.decode(UInt16.self, forKey: .productID)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        disabled = try container.decodeIfPresent(Bool.self, forKey: .disabled) ?? false
        // 未知设定项 (来自未来版本) 忽略, 不让整条设备解码失败
        let rawOverrides = try container.decodeIfPresent([String].self, forKey: .overrides) ?? []
        overrides = Set(rawOverrides.compactMap { DeviceScrollSetting(rawValue: $0) })
        scroll = try container.decodeIfPresent(OPTIONS_SCROLL_DEFAULT.self, forKey: .scroll) ?? OPTIONS_SCROLL_DEFAULT()
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(vendorID, forKey: .vendorID)
        try container.encode(productID, forKey: .productID)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(displayName, forKey: .displayName)
        try container.encode(disabled, forKey: .disabled)
        try container.encode(overrides.map { $0.rawValue }.sorted(), forKey: .overrides)
        try container.encode(scroll, forKey: .scroll)
    }
}

extension ScrollDevice {
    func getName() -> String {
        if let customName = displayName, customName.count > 0 {
            return customName
        }
        if name.count > 0 {
            return name
        }
        return identity
    }

    func isOverridden(_ setting: DeviceScrollSetting) -> Bool {
        return overrides.contains(setting)
    }

    /// 开始覆盖: 先把当前 (全局) 生效值物化到本设备, 再标记为覆盖
    func beginOverriding(_ setting: DeviceScrollSetting, from base: OPTIONS_SCROLL_DEFAULT = Options.shared.scroll) {
        guard !overrides.contains(setting) else { return }
        var values = ResolvedScrollOptions(scroll)
        setting.merge(from: ResolvedScrollOptions(base), into: &values)
        apply(values, for: setting)
        overrides.insert(setting)
    }

    /// 停止覆盖, 回到继承
    func inherit(_ setting: DeviceScrollSetting) {
        overrides.remove(setting)
    }

    /// 已覆盖且当前与全局不同 (按界面显示精度) 的设定项
    func differingSettings(from base: OPTIONS_SCROLL_DEFAULT = Options.shared.scroll) -> Set<DeviceScrollSetting> {
        let global = ResolvedScrollOptions(base).visible
        let own = ResolvedScrollOptions(scroll).visible
        return overrides.filter { setting in
            var candidate = global
            setting.merge(from: own, into: &candidate)
            return candidate != global
        }
    }

    /// 把 values 中属于本设定项的字段写入 scroll 容器 (触发持久化)
    private func apply(_ values: ResolvedScrollOptions, for setting: DeviceScrollSetting) {
        switch setting {
        case .smooth:
            scroll.smooth = values.smooth
            scroll.smoothVertical = values.smoothVertical
            scroll.smoothHorizontal = values.smoothHorizontal
            scroll.smoothSimTrackpad = values.smoothSimTrackpad
        case .reverse:
            scroll.reverse = values.reverse
            scroll.reverseVertical = values.reverseVertical
            scroll.reverseHorizontal = values.reverseHorizontal
        case .step:
            scroll.step = values.step
        case .speed:
            scroll.speed = values.speed
        case .duration:
            scroll.duration = values.duration
        }
    }
}

/// 滚动配置解析: 全局 → 例外应用 (inherit / custom / disabled) → 例外设备 (按设定项覆盖)
enum ScrollPolicyResolver {

    /// Mos 是否处理该滚动事件. 应用与设备需各自通过:
    /// - 应用: 未列出时取决于应用白名单; 列出时取决于 scrollMode 与白名单成员 (见 Application.appliesScroll)
    /// - 设备: 未列出时取决于设备白名单; 列出时取决于是否停用
    static func isActive(
        application: Application?,
        device: ScrollDevice?,
        applicationAllowlist: Bool,
        deviceAllowlist: Bool
    ) -> Bool {
        let applicationActive = application?.appliesScroll(allowlistEnabled: applicationAllowlist) ?? !applicationAllowlist
        return applicationActive && isDeviceActive(device, deviceAllowlist: deviceAllowlist)
    }

    static func isDeviceActive(_ device: ScrollDevice?, deviceAllowlist: Bool) -> Bool {
        return device.map { !$0.disabled } ?? !deviceAllowlist
    }

    /// 生效配置 (不判断 isActive)
    static func resolve(application: Application?, device: ScrollDevice?, global: OPTIONS_SCROLL_DEFAULT) -> ResolvedScrollOptions {
        let base = application?.scrollMode == .custom ? application!.scroll : global
        var values = ResolvedScrollOptions(base)
        if let device = device, !device.overrides.isEmpty {
            let own = ResolvedScrollOptions(device.scroll)
            for setting in device.overrides {
                setting.merge(from: own, into: &values)
            }
        }
        return values
    }

    static func isActive(application: Application?, device: ScrollDevice?) -> Bool {
        return isActive(
            application: application,
            device: device,
            applicationAllowlist: Options.shared.application.allowlist,
            deviceAllowlist: Options.shared.device.allowlist
        )
    }

    static func resolve(application: Application?, device: ScrollDevice?) -> ResolvedScrollOptions {
        return resolve(application: application, device: device, global: Options.shared.scroll)
    }
}
