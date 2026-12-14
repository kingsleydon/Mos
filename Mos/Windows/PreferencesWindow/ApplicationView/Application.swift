//
//  Application.swift
//  Mos
//  应用程序对象 (v2: 滚动域与按键域独立策略开关 + 独立配置草稿 + 逐条容错持久化)
//  Created by Caldis on 2018/2/20.
//  Copyright © 2018年 Caldis. All rights reserved.
//

import Cocoa

class Application: Codable, Equatable, ScrollProfile {

    // 持久化元版本 (不在 CLI 交互设置范围内)
    var schemaVersion: Int = OptionsSchemaVersion.current

    // 基础身份
    var path: String // executablePath or bundlePath
    var bundleIdentifier: String? = nil {
        didSet { Options.shared.markChanged(.application) }
    }
    var displayName: String? = "" {
        didSet { Options.shared.markChanged(.application) }
    }

    // 滚动域 (与按键域完全独立). 唯一存储: 覆盖项 + 是否停用; scrollMode 由二者推导
    /// 已覆盖的滚动设定项; 未覆盖的设定项沿用全局配置. 停用时保留为草稿, 恢复后继续生效
    var overrides: Set<ScrollSetting> = [] {
        didSet { Options.shared.markChanged(.application) }
    }
    var scrollDisabled = false {
        didSet { Options.shared.markChanged(.application) }
    }
    /// 上游 v2 的整体模式: 停用 → disabled; 无覆盖项 → inherit; 有覆盖项 → custom
    var scrollMode: ScrollAppPolicyMode {
        get { scrollDisabled ? .disabled : (overrides.isEmpty ? .inherit : .custom) }
        set {
            scrollDisabled = newValue == .disabled
            switch newValue {
            case .inherit:
                overrides = []
            case .custom where overrides.isEmpty:
                // 整体切换为自定义 = 覆盖全部设定项 (与上游 Copy-on-Fork 语义一致)
                overrides = supportedSettings
            case .custom, .disabled:
                break
            }
        }
    }
    var supportedSettings: Set<ScrollSetting> {
        return Set(ScrollSetting.allCases)
    }
    var activeOverrides: Set<ScrollSetting> {
        return scrollDisabled ? [] : overrides
    }
    /// 界面的 "在此应用中启用 Mos" 开关: 读取滚动是否停用 (界面只配置滚动);
    /// 关闭时滚动与按键一并停用, 重新启用时按键恢复为继承 (有独立绑定时为自定义)
    var disabled: Bool {
        get { scrollDisabled }
        set {
            scrollDisabled = newValue
            if newValue {
                buttonMode = .disabled
            } else if buttonMode == .disabled {
                let hasBindings = !buttons.binding.isEmpty || !preservedUnknownButtonBindings.isEmpty
                buttonMode = hasBindings ? .custom : .inherit
            }
        }
    }

    /// 由整体模式与记录的覆盖项得出覆盖集 (init / 解码 / CLI 共用):
    /// inherit 无覆盖; custom 未记录覆盖项 (上游/旧版整体自定义) 即覆盖全部; disabled 保留草稿
    static func normalizedOverrides(mode: ScrollAppPolicyMode, recorded: Set<ScrollSetting>?) -> Set<ScrollSetting> {
        switch mode {
        case .inherit: return []
        case .custom: return (recorded?.isEmpty ?? true) ? Set(ScrollSetting.allCases) : recorded!
        case .disabled: return recorded ?? []
        }
    }
    /// 仅在开启滚动白名单 (Options.shared.application.allowlist == true) 时生效:
    /// 决定该应用是否命中滚动白名单, 防止新增纯按键应用条目误开启滚动处理.
    var includedInScrollAllowlist: Bool = true {
        didSet { Options.shared.markChanged(.application) }
    }
    var scroll = OPTIONS_SCROLL_DEFAULT() {
        didSet { Options.shared.markChanged(.application) }
    }

    // 按键域 (与滚动域完全独立; 独立保存策略模式与绑定草稿)
    var buttonMode: ButtonAppPolicyMode = .inherit {
        didSet { Options.shared.markChanged(.application) }
    }
    var buttons = OPTIONS_BUTTONS_DEFAULT() {
        didSet { Options.shared.markChanged(.application) }
    }

    /// 单应用维度保留的未来版本未知按钮绑定 (非 Codable 瞬态缓存, encode 时按原相对位置合回).
    var preservedUnknownButtonBindings: [PreservedUnknownItem] = []

    /// 滚动域继承开关兼容桥接 (不影响 buttonMode).
    var inherit: Bool {
        get { scrollMode == .inherit }
        set { scrollMode = newValue ? .inherit : .custom }
    }

    // CodingKeys (兼顾 v1 旧键 `inherit` 读写兼容)
    enum CodingKeys: String, CodingKey {
        case schemaVersion
        case path
        case bundleIdentifier
        case displayName
        case inherit
        case scrollMode
        case overrides
        case includedInScrollAllowlist
        case scroll
        case buttonMode
        case buttons
        /// kingsleydon/Mos 4.3 fork 的 "在该应用中停用 Mos" (只读, 映射为滚动与按键均 disabled)
        case legacyForkDisabled = "disabled"
    }

    // 初始化 (始终深拷贝传入容器, 避免与全局 Options.shared.scroll / .buttons 引用别名污染)
    init(
        path: String,
        bundleIdentifier: String? = nil,
        scroll: OPTIONS_SCROLL_DEFAULT? = nil,
        scrollMode: ScrollAppPolicyMode = .inherit,
        includedInScrollAllowlist: Bool = true,
        buttons: OPTIONS_BUTTONS_DEFAULT? = nil,
        buttonMode: ButtonAppPolicyMode = .inherit
    ) {
        self.schemaVersion = OptionsSchemaVersion.current
        self.path = path
        self.bundleIdentifier = bundleIdentifier
        self.scrollDisabled = scrollMode == .disabled
        // designated init 内赋值不触发 didSet: 整体自定义 = 覆盖全部设定项
        self.overrides = Application.normalizedOverrides(mode: scrollMode, recorded: nil)
        self.includedInScrollAllowlist = includedInScrollAllowlist
        self.scroll = scroll?.clone() ?? OPTIONS_SCROLL_DEFAULT()
        self.buttonMode = buttonMode
        self.buttons = buttons?.clone() ?? OPTIONS_BUTTONS_DEFAULT()
    }

    // MARK: - Codable (v1 + v2 兼容解码与分层容错)

    required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? OptionsSchemaVersion.legacyV1
        path = try container.decodeIfPresent(String.self, forKey: .path) ?? ""
        bundleIdentifier = try container.decodeIfPresent(String.self, forKey: .bundleIdentifier)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName) ?? ""

        // 滚动域: 优先读取 v2 scrollMode; 缺失时按 v1 inherit 布尔 / kingsley fork disabled 映射
        var mode: ScrollAppPolicyMode
        if let explicitScrollMode = try container.decodeIfPresent(ScrollAppPolicyMode.self, forKey: .scrollMode) {
            mode = explicitScrollMode
        } else {
            let legacyInherit = try container.decodeIfPresent(Bool.self, forKey: .inherit) ?? true
            mode = legacyInherit ? .inherit : .custom
        }
        let legacyForkDisabled = try container.decodeIfPresent(Bool.self, forKey: .legacyForkDisabled) ?? false
        if legacyForkDisabled && !container.contains(.scrollMode) {
            mode = .disabled
        }
        scrollDisabled = mode == .disabled
        includedInScrollAllowlist = try container.decodeIfPresent(Bool.self, forKey: .includedInScrollAllowlist) ?? true
        scroll = try container.decodeIfPresent(OPTIONS_SCROLL_DEFAULT.self, forKey: .scroll) ?? OPTIONS_SCROLL_DEFAULT()
        // 覆盖项: 新版按设定项记录; 旧版/上游只有整体模式
        let recordedOverrides = (try container.decodeIfPresent([String].self, forKey: .overrides))
            .map { Set($0.compactMap { ScrollSetting(rawValue: $0) }) }
        overrides = Application.normalizedOverrides(mode: mode, recorded: recordedOverrides)

        // 按键域: 使用 RawJSONValue 逐条容错解码 buttons.binding, 防止单条未知/损坏绑定导致整应用或整表清空
        let explicitButtonMode = try container.decodeIfPresent(ButtonAppPolicyMode.self, forKey: .buttonMode)
        var decodedBindings: [ButtonBinding] = []
        var decodedUnknowns: [PreservedUnknownItem] = []
        var hasExplicitButtonsObject = false

        if container.contains(.buttons) {
            let rawButtons = try container.decodeIfPresent(OptionsCodec.RawJSONValue.self, forKey: .buttons)
            if let rawButtons, case let .object(buttonsObject) = rawButtons {
                hasExplicitButtonsObject = true
                if let rawBindingValue = buttonsObject["binding"] {
                    if case let .array(rawBindingArray) = rawBindingValue {
                        let foundationArray = rawBindingArray.map { $0.toFoundationObject() }
                        let parsed = OptionsCodec.decodeButtonBindingsWithIndexedUnknowns(fromJSONArray: foundationArray)
                        decodedBindings = parsed.bindings
                        decodedUnknowns = parsed.unknownItems
                    }
                }
            }
        }

        buttons = OPTIONS_BUTTONS_DEFAULT(binding: decodedBindings)
        preservedUnknownButtonBindings = decodedUnknowns

        if let explicitButtonMode {
            buttonMode = explicitButtonMode
        } else if legacyForkDisabled {
            buttonMode = .disabled
        } else if !hasExplicitButtonsObject {
            // v1: buttons 缺失或为 null → 继承全局
            buttonMode = .inherit
        } else if decodedBindings.isEmpty && decodedUnknowns.isEmpty {
            // v1: buttons = { "binding": [] } → 禁用按键映射
            buttonMode = .disabled
        } else {
            // v1: buttons = { "binding": [非空] } → 独立绑定列表
            buttonMode = .custom
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(max(schemaVersion, OptionsSchemaVersion.current), forKey: .schemaVersion)
        try container.encode(path, forKey: .path)
        try container.encodeIfPresent(bundleIdentifier, forKey: .bundleIdentifier)
        try container.encodeIfPresent(displayName, forKey: .displayName)
        // 同步镜像写出旧键 inherit, 便于降级回旧版 Mos 时仍能保留原有滚动例外语义
        try container.encode(scrollMode == .inherit, forKey: .inherit)
        try container.encode(scrollMode, forKey: .scrollMode)
        try container.encode(overrides.map { $0.rawValue }.sorted(), forKey: .overrides)
        try container.encode(includedInScrollAllowlist, forKey: .includedInScrollAllowlist)
        // 未覆盖的设定项写入当前全局值: 只认整体模式的旧版/上游 Mos 读取 custom 条目时仍得到正确的生效配置.
        // 本版本读取时, 未覆盖字段的本地值不参与解析, 开始覆盖时也会重新从生效值物化
        try container.encode(persistedScroll(), forKey: .scroll)
        try container.encode(buttonMode, forKey: .buttonMode)

        // 按原索引合并未知按钮绑定写回
        let mergedBindingsArray = try OptionsCodec.mergedButtonBindingJSONArray(
            buttons.binding,
            mergingIndexedUnknowns: preservedUnknownButtonBindings
        )
        if let rawBindings = OptionsCodec.RawJSONValue(foundationObject: mergedBindingsArray) {
            let rawButtonsObject = OptionsCodec.RawJSONValue.object(["binding": rawBindings])
            try container.encode(rawButtonsObject, forKey: .buttons)
        } else {
            try container.encode(buttons, forKey: .buttons)
        }
    }

    // Equatable
    static func == (a: Application, b: Application) -> Bool {
        return a.path == b.path
    }
}

/**
 * 工具函数
 */
extension Application {
    // 基本信息
    func getIcon() -> NSImage {
        return Utils.getApplicationIcon(fromPath: path)
    }
    func getName() -> String {
        if let name = displayName, name.count > 0 {
            return name
        }
        return Utils.getApplicationName(fromPath: path)
    }

    // MARK: - 滚动域解析

    /// 判断当前应用条目是否应应用 Mos 滚动处理 (处理白名单成员关系与 scrollMode == .disabled).
    func appliesScroll(allowlistEnabled: Bool) -> Bool {
        if allowlistEnabled && !includedInScrollAllowlist {
            return false
        }
        return scrollMode != .disabled
    }

    /// 本应用的生效滚动配置 (全局 + 本应用覆盖项; 不含停用判断与例外设备)
    func resolvedScrollValues() -> ScrollValues {
        return ScrollPolicyResolver.resolve(application: self, device: nil)
    }

    /// 停用时为 nil (原生滚动透传)
    private var activeScrollValues: ScrollValues? {
        return scrollMode == .disabled ? nil : resolvedScrollValues()
    }

    func getStep() -> Double {
        return resolvedScrollValues().step
    }
    func getSpeed() -> Double {
        return resolvedScrollValues().speed
    }
    func getDuration() -> Double {
        return resolvedScrollValues().durationTransition
    }

    // 覆盖项的值完全来自应用自身配置, 不受全局开关联动 (见 #1011); 未覆盖的设定项跟随全局
    func isSmooth(_ block: Bool) -> Bool { return activeScrollValues?.isSmooth(block) ?? false }
    func isReverse() -> Bool { return activeScrollValues?.reverse ?? false }
    func isReverseVertical() -> Bool { return activeScrollValues?.isReverseVertical ?? false }
    func isReverseHorizontal() -> Bool { return activeScrollValues?.isReverseHorizontal ?? false }
    func isSmoothVertical(_ block: Bool) -> Bool { return activeScrollValues?.isSmoothVertical(block) ?? false }
    func isSmoothHorizontal(_ block: Bool) -> Bool { return activeScrollValues?.isSmoothHorizontal(block) ?? false }

    /// 滚动热键: 覆盖时取应用自身配置, 否则跟随全局; 停用时无热键
    func scrollHotkey(_ setting: ScrollSetting) -> ScrollHotkey? {
        if scrollMode == .disabled { return nil }
        let source = isOverridden(setting) ? scroll : Options.shared.scroll
        switch setting {
        case .dash: return source.dash
        case .toggle: return source.toggle
        case .block: return source.block
        default: return nil
        }
    }

    // MARK: - 按键域解析

    func getButtonBindings() -> [ButtonBinding] {
        switch buttonMode {
        case .inherit:
            return Options.shared.buttons.binding
        case .custom:
            return buttons.binding
        case .disabled:
            return []
        }
    }
}

private extension Application {
    /// 持久化快照: custom 时未覆盖的设定项取当前全局值 (只认整体模式的读取方只在 custom 时读取 scroll);
    /// inherit / disabled 原样保留草稿
    func persistedScroll() -> OPTIONS_SCROLL_DEFAULT {
        guard scrollMode == .custom else { return scroll }
        var values = Options.shared.scroll.values
        ScrollPolicyResolver.merge(self, into: &values)
        return OPTIONS_SCROLL_DEFAULT(values: values, durationBeforeSimTrackpadLock: scroll.durationBeforeSimTrackpadLock)
    }
}
