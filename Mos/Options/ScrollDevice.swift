//
//  ScrollDevice.swift
//  Mos
//  例外设备: 按 VendorID/ProductID 识别的鼠标, 可停用 Mos 或单独覆盖部分滚动设定
//

import Cocoa

class ScrollDevice: Codable, Equatable, ScrollProfile {

    // 身份: 同型号 (VendorID/ProductID 相同) 的设备共用一条配置
    let vendorID: UInt16
    let productID: UInt16
    var identity: String { return ScrollDevice.identity(vendorID: vendorID, productID: productID) }
    // IORegistry 中的产品名
    var name: String
    // 配置: 自定义名称
    var displayName: String? = "" {
        didSet { Options.shared.markChanged(.device) }
    }
    // 配置: 在该设备上停用 Mos (滚动原样放行, 鼠标按键不经过 Mos)
    var disabled = false {
        didSet { Options.shared.markChanged(.device) }
    }
    // 配置: 已覆盖的设定项 (未覆盖的沿用应用或全局配置)
    var overrides: Set<ScrollSetting> = [] {
        didSet { Options.shared.markChanged(.device) }
    }
    // 配置: 覆盖值 (只读取 overrides 中的设定项)
    var scroll = OPTIONS_SCROLL_DEFAULT() {
        didSet { Options.shared.markChanged(.device) }
    }
    var supportedSettings: Set<ScrollSetting> {
        return ScrollSetting.deviceSupported
    }
    var activeOverrides: Set<ScrollSetting> {
        return disabled ? [] : overrides
    }
    var isEditable: Bool {
        return !disabled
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
        overrides = Set(rawOverrides.compactMap { ScrollSetting(rawValue: $0) }).intersection(ScrollSetting.deviceSupported)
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
}
