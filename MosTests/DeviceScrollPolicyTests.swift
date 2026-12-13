//
//  DeviceScrollPolicyTests.swift
//  MosTests
//
//  例外设备: 解析顺序 (全局 → 应用 → 设备), 停用 / 白名单, 持久化与 fork 配置兼容
//

import Cocoa
import XCTest
@testable import Mos_Debug

final class DeviceScrollPolicyTests: XCTestCase {

    private var savedGlobal: OPTIONS_SCROLL_DEFAULT!
    private var savedApplicationAllowlist = false
    private var savedDevice: OPTIONS_DEVICE_DEFAULT!

    override func setUp() {
        super.setUp()
        savedGlobal = Options.shared.scroll
        savedApplicationAllowlist = Options.shared.application.allowlist
        savedDevice = Options.shared.device
        Options.shared.withReadingLockForTests {
            Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
            Options.shared.application.allowlist = false
            Options.shared.device = OPTIONS_DEVICE_DEFAULT()
        }
    }

    override func tearDown() {
        Options.shared.withReadingLockForTests {
            Options.shared.scroll = savedGlobal
            Options.shared.application.allowlist = savedApplicationAllowlist
            Options.shared.device = savedDevice
        }
        super.tearDown()
    }

    private func makeDevice() -> ScrollDevice {
        return ScrollDevice(vendorID: 0x046d, productID: 0xb034, name: "MX Master 3S")
    }

    // MARK: - 解析

    func testDeviceWithoutOverridesFollowsGlobal() {
        Options.shared.scroll.reverse = true
        Options.shared.scroll.step = 12
        let resolved = ScrollPolicyResolver.resolve(application: nil, device: makeDevice())
        XCTAssertEqual(resolved, Options.shared.scroll.values)
    }

    func testDeviceOverrideIgnoresGlobalWhileOtherSettingsFollowIt() {
        Options.shared.scroll.reverse = true
        Options.shared.scroll.smooth = true
        let device = makeDevice()
        device.beginOverriding([.reverse])
        device.scroll.reverse = false

        XCTAssertFalse(ScrollPolicyResolver.resolve(application: nil, device: device).isReverseVertical)
        XCTAssertTrue(ScrollPolicyResolver.resolve(application: nil, device: device).isSmooth(false))
        Options.shared.scroll.smooth = false
        XCTAssertFalse(ScrollPolicyResolver.resolve(application: nil, device: device).isSmooth(false),
                       "settings the device does not override must follow later global changes")
    }

    func testBeginOverridingStartsFromGlobalValue() {
        Options.shared.scroll.speed = 6.5
        let device = makeDevice()
        device.scroll.speed = 1
        device.beginOverriding([.speed])
        XCTAssertEqual(device.scroll.speed, 6.5, "overriding must start from the value the user was seeing")
    }

    func testDeviceOverridesApplyOnTopOfCustomApplication() {
        let application = Application(path: "/Applications/DevicePolicyTest.app", scrollMode: .custom)
        application.scroll.step = 20
        application.scroll.reverse = true
        let device = makeDevice()
        device.beginOverriding([.reverse])
        device.scroll.reverse = false

        let resolved = ScrollPolicyResolver.resolve(application: application, device: device)
        XCTAssertFalse(resolved.reverse, "the device override wins over the application")
        XCTAssertEqual(resolved.step, 20, "settings the device does not override come from the application")
    }

    func testInheritingApplicationUsesGlobalBeneathDevice() {
        Options.shared.scroll.step = 15
        let application = Application(path: "/Applications/DevicePolicyTest.app", scrollMode: .inherit)
        application.scroll.step = 99
        XCTAssertEqual(ScrollPolicyResolver.resolve(application: application, device: makeDevice()).step, 15)
    }

    func testSmoothOverrideCarriesAxisAndTrackpadFlags() {
        Options.shared.scroll.smoothSimTrackpad = false
        let device = makeDevice()
        device.beginOverriding([.smooth])
        device.scroll.smoothSimTrackpad = true
        device.scroll.smoothHorizontal = false
        let resolved = ScrollPolicyResolver.resolve(application: nil, device: device)
        XCTAssertTrue(resolved.smoothSimTrackpad)
        XCTAssertFalse(resolved.isSmoothHorizontal(false))
    }

    func testDifferingSettingsIgnoreOverridesEqualToGlobal() {
        let device = makeDevice()
        device.beginOverriding([.step])
        XCTAssertTrue(device.differingSettings().isEmpty)
        device.scroll.step = Options.shared.scroll.step + 0.001
        XCTAssertTrue(device.differingSettings().isEmpty, "sub-display differences are not shown")
        device.scroll.step = Options.shared.scroll.step + 1
        XCTAssertEqual(device.differingSettings(), [.step])
    }

    // MARK: - 停用 / 白名单

    func testDisabledDeviceIsInactive() {
        let device = makeDevice()
        XCTAssertTrue(ScrollPolicyResolver.isActive(application: nil, device: device))
        device.disabled = true
        XCTAssertFalse(ScrollPolicyResolver.isActive(application: nil, device: device))
    }

    func testDeviceAllowlistOnlyAdmitsListedEnabledDevices() {
        Options.shared.device.allowlist = true
        XCTAssertFalse(ScrollPolicyResolver.isActive(application: nil, device: nil), "unlisted devices are ignored")
        XCTAssertTrue(ScrollPolicyResolver.isActive(application: nil, device: makeDevice()))
    }

    func testApplicationAndDeviceMustBothBeActive() {
        let disabledApplication = Application(path: "/Applications/DevicePolicyTest.app", scrollMode: .disabled)
        XCTAssertFalse(ScrollPolicyResolver.isActive(application: disabledApplication, device: makeDevice()))
        Options.shared.application.allowlist = true
        XCTAssertFalse(ScrollPolicyResolver.isActive(application: nil, device: makeDevice()))
    }

    func testPointingBypassIsOffWithoutConfiguredDevices() {
        Options.shared.device.allowlist = true
        let event = CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown, mouseCursorPosition: .zero, mouseButton: .center)!
        XCTAssertFalse(InputBypass.shouldBypassPointingEvent(event), "an empty device list must not block any mouse")
    }

    func testBypassedPressAlsoBypassesItsRelease() {
        Options.shared.device.devices.append(makeDevice())
        Options.shared.device.allowlist = true
        let tracker = BypassedPressTracker()
        let down = CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown, mouseCursorPosition: .zero, mouseButton: .center)!
        let up = CGEvent(mouseEventSource: nil, mouseType: .otherMouseUp, mouseCursorPosition: .zero, mouseButton: .center)!
        // 合成事件无法识别来源设备, 白名单下视为未列出
        XCTAssertTrue(tracker.shouldBypass(down, type: .otherMouseDown))
        Options.shared.device.allowlist = false
        XCTAssertTrue(tracker.shouldBypass(up, type: .otherMouseUp), "the release follows its bypassed press")
        XCTAssertFalse(tracker.shouldBypass(up, type: .otherMouseUp), "each release pairs with one press")
    }

    func testKeyboardEventsAreNeverTrackedAsBypassed() {
        Options.shared.device.devices.append(makeDevice())
        Options.shared.device.allowlist = true
        let key = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true)!
        XCTAssertFalse(BypassedPressTracker().shouldBypass(key, type: .keyDown))
    }

    // MARK: - 持久化

    func testDeviceRoundTripsThroughJSON() throws {
        let device = makeDevice()
        device.displayName = "Desk mouse"
        device.disabled = true
        device.beginOverriding([.speed])
        device.scroll.speed = 7
        let data = try Options.encodeDevices([device], mergingUnknowns: [])
        let decoded = Options.decodeDevices(from: data)
        XCTAssertEqual(decoded.devices.count, 1)
        let restored = try XCTUnwrap(decoded.devices.first)
        XCTAssertEqual(restored.identity, "046d:b034")
        XCTAssertEqual(restored.displayName, "Desk mouse")
        XCTAssertTrue(restored.disabled)
        XCTAssertEqual(restored.overrides, [.speed])
        XCTAssertEqual(restored.scroll.speed, 7)
    }

    func testUnknownDeviceEntriesArePreserved() throws {
        let raw = """
        [{"vendorID":1133,"productID":45108,"name":"MX","overrides":["speed","futureSetting"]},
         {"futureShape":true}]
        """.data(using: .utf8)!
        let decoded = Options.decodeDevices(from: raw)
        XCTAssertEqual(decoded.devices.count, 1)
        XCTAssertEqual(decoded.devices.first?.overrides, [.speed], "unknown settings are dropped, not the whole device")
        XCTAssertEqual(decoded.unknownElements.count, 1)
        let reencoded = try Options.encodeDevices(decoded.devices, mergingUnknowns: decoded.unknownElements)
        let array = try XCTUnwrap(try JSONSerialization.jsonObject(with: reencoded) as? [Any])
        XCTAssertEqual(array.count, 2)
    }

    func testDeviceScrollContainerRoutesToDeviceGroup() {
        let options = Options()
        var received: [OptionsGroup] = []
        options.observe([.scroll, .application, .device]) { received.append($0) }
        let device = makeDevice()
        options.withReadingLockForTests {
            options.device.devices.append(device)
        }
        options.markChanged(scrollContainer: device.scroll)
        options.markChanged(scrollContainer: OPTIONS_SCROLL_DEFAULT())
        XCTAssertEqual(received, [.device, .application])
    }

    // MARK: - kingsleydon/Mos 4.3 fork 配置兼容

    func testForkDisabledApplicationMapsToDisabledModes() throws {
        let raw = """
        {"path":"/Applications/Forked.app","disabled":true,"inherit":true,"overrides":[]}
        """.data(using: .utf8)!
        let app = try JSONDecoder().decode(Application.self, from: raw)
        XCTAssertEqual(app.scrollMode, .disabled)
        XCTAssertEqual(app.buttonMode, .disabled)
    }

    func testForkPartialOverridesBecomeCustomApplication() throws {
        let raw = """
        {"path":"/Applications/Forked.app","disabled":false,"inherit":false,"overrides":["speed"],
         "scroll":{"smooth":true,"reverse":true,"reverseVertical":true,"reverseHorizontal":true,
                   "step":33.6,"speed":6,"duration":4.35,"deadZone":1,"smoothSimTrackpad":false,
                   "smoothVertical":true,"smoothHorizontal":true}}
        """.data(using: .utf8)!
        let app = try JSONDecoder().decode(Application.self, from: raw)
        XCTAssertEqual(app.scrollMode, .custom)
        XCTAssertEqual(app.overrides, [.speed], "fork per-setting overrides load unchanged")
        XCTAssertEqual(app.scroll.speed, 6)
        XCTAssertEqual(app.buttonMode, .inherit)
    }
}
