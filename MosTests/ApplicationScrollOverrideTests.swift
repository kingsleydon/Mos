//
//  ApplicationScrollOverrideTests.swift
//  MosTests
//
//  例外应用按设定项继承: 默认完整继承, 单独覆盖的设定项不受全局变化影响;
//  scrollMode 与覆盖项同步; 与上游 v2 (整体 custom) / 旧版数据的读写兼容
//

import Cocoa
import XCTest
@testable import Mos_Debug

final class ApplicationScrollOverrideTests: XCTestCase {

    private var savedGlobal: OPTIONS_SCROLL_DEFAULT!

    override func setUp() {
        super.setUp()
        savedGlobal = Options.shared.scroll
        Options.shared.withReadingLockForTests {
            Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
        }
    }

    override func tearDown() {
        Options.shared.withReadingLockForTests {
            Options.shared.scroll = savedGlobal
        }
        super.tearDown()
    }

    private func makeApplication(_ mode: ScrollAppPolicyMode = .inherit) -> Application {
        return Application(path: "/Applications/OverrideTest.app", scrollMode: mode)
    }

    private func decode(_ json: String) throws -> Application {
        return try JSONDecoder().decode(Application.self, from: json.data(using: .utf8)!)
    }

    private func encode(_ application: Application) throws -> [String: Any] {
        let data = try JSONEncoder().encode(application)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: - 解析

    func testOverridingOneSettingKeepsTheRestFollowingGlobal() {
        let application = makeApplication()
        application.beginOverriding([.step])
        application.scroll.step = 40

        Options.shared.scroll.speed = 7
        Options.shared.scroll.step = 10
        XCTAssertEqual(application.getStep(), 40, "the overridden setting ignores global changes")
        XCTAssertEqual(application.getSpeed(), 7, "settings that are not overridden follow later global changes")
    }

    func testOverriddenHotkeyReplacesGlobalOnlyForThatRole() {
        Options.shared.scroll.dash = ScrollHotkey(type: .keyboard, code: KeyCode.optionL)
        Options.shared.scroll.toggle = ScrollHotkey(type: .keyboard, code: KeyCode.shiftL)
        let application = makeApplication()
        application.beginOverriding([.dash])
        application.scroll.dash = nil

        XCTAssertNil(ScrollUtils.shared.optionsDashKey(application: application))
        XCTAssertEqual(ScrollUtils.shared.optionsToggleKey(application: application)?.code, KeyCode.shiftL)
    }

    func testDisabledApplicationHasNoHotkeys() {
        let application = makeApplication(.disabled)
        XCTAssertNil(ScrollUtils.shared.optionsDashKey(application: application))
        XCTAssertFalse(application.isSmooth(false))
    }

    // MARK: - scrollMode 同步

    func testOverridesDriveScrollMode() {
        let application = makeApplication()
        application.beginOverriding([.reverse])
        XCTAssertEqual(application.scrollMode, .custom)
        application.inherit([.reverse])
        XCTAssertEqual(application.scrollMode, .inherit)
        XCTAssertTrue(application.overrides.isEmpty)
    }

    func testWholeCustomModeOverridesEverySetting() {
        let application = makeApplication()
        application.scrollMode = .custom
        XCTAssertEqual(application.overrides, Set(ScrollSetting.allCases))
        application.scrollMode = .inherit
        XCTAssertTrue(application.overrides.isEmpty)
    }

    func testDisablingKeepsOverridesAsDraft() {
        let application = makeApplication()
        application.beginOverriding([.speed])
        application.scrollMode = .disabled
        XCTAssertEqual(application.overrides, [.speed])
        application.inherit([.speed])
        XCTAssertEqual(application.scrollMode, .disabled, "editing overrides never re-enables a disabled app")
    }

    func testEnabledSwitchTurnsScrollingAndButtonsOffTogether() {
        let application = Application(path: "/Applications/Off.app")
        application.overrides = [.speed]
        application.disabled = true
        XCTAssertEqual(application.scrollMode, .disabled)
        XCTAssertEqual(application.buttonMode, .disabled)
        XCTAssertTrue(application.activeOverrides.isEmpty)
        XCTAssertEqual(application.overrides, [.speed], "overrides stay as a draft while Mos is off")

        application.disabled = false
        XCTAssertEqual(application.scrollMode, .custom)
        XCTAssertEqual(application.buttonMode, .inherit, "buttons without their own bindings go back to following global")
    }

    func testEnablingRestoresCustomButtonsWhenBindingsExist() {
        let application = Application(path: "/Applications/Off.app")
        application.buttons = OPTIONS_BUTTONS_DEFAULT(binding: [ButtonBinding(triggerEvent: RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil), systemShortcutName: "copy", isEnabled: true)])
        application.disabled = true
        application.disabled = false
        XCTAssertEqual(application.buttonMode, .custom)
    }

    func testEnablingLeavesNonDisabledButtonModeAlone() {
        let application = Application(path: "/Applications/Off.app")
        application.scrollMode = .disabled  // e.g. from the CLI, buttons untouched
        application.buttonMode = .custom
        application.disabled = false
        XCTAssertEqual(application.scrollMode, .inherit)
        XCTAssertEqual(application.buttonMode, .custom)
    }

    func testEditingBackToGlobalValueRestoresInheritance() {
        let application = makeApplication()
        application.beginOverriding([.step])
        application.scroll.step = Options.shared.scroll.step + 5
        application.inheritSettingsMatchingGlobal([.step])
        XCTAssertEqual(application.overrides, [.step])
        application.scroll.step = Options.shared.scroll.step
        application.inheritSettingsMatchingGlobal([.step])
        XCTAssertTrue(application.overrides.isEmpty)
        XCTAssertEqual(application.scrollMode, .inherit)
    }

    // MARK: - 持久化兼容

    func testUpstreamCustomEntryOverridesEverything() throws {
        let application = try decode("""
        {"path":"/Applications/Upstream.app","scrollMode":"custom","scroll":{"smooth":true,"reverse":true,"reverseVertical":true,"reverseHorizontal":true,"step":21,"speed":3,"duration":4.35,"deadZone":1,"smoothSimTrackpad":false,"smoothVertical":true,"smoothHorizontal":true}}
        """)
        XCTAssertEqual(application.overrides, Set(ScrollSetting.allCases))
        Options.shared.scroll.speed = 9
        XCTAssertEqual(application.getStep(), 21)
        XCTAssertNotEqual(application.getSpeed(), 9, "upstream custom entries keep their full copy")
    }

    func testLegacyInheritFalseEntryOverridesEverything() throws {
        let application = try decode("""
        {"path":"/Applications/Legacy.app","inherit":false,"scroll":{"smooth":true,"reverse":true,"reverseVertical":true,"reverseHorizontal":true,"step":21,"speed":3,"duration":4.35,"deadZone":1,"smoothSimTrackpad":false,"smoothVertical":true,"smoothHorizontal":true}}
        """)
        XCTAssertEqual(application.scrollMode, .custom)
        XCTAssertEqual(application.overrides, Set(ScrollSetting.allCases))
    }

    func testPartialOverridesRoundTrip() throws {
        let application = makeApplication()
        application.beginOverriding([.speed, .dash])
        application.scroll.speed = 8
        let restored = try JSONDecoder().decode(Application.self, from: JSONEncoder().encode(application))
        XCTAssertEqual(restored.scrollMode, .custom)
        XCTAssertEqual(restored.overrides, [.speed, .dash])
        XCTAssertEqual(restored.getSpeed(), 8)
    }

    func testEncodedScrollCarriesEffectiveValuesForUpstreamReaders() throws {
        Options.shared.scroll.step = 55
        let application = makeApplication()
        application.scroll.step = 1
        application.beginOverriding([.speed])
        application.scroll.speed = 8
        let json = try encode(application)
        XCTAssertEqual(json["scrollMode"] as? String, "custom")
        XCTAssertEqual(json["overrides"] as? [String], ["speed"])
        let scroll = try XCTUnwrap(json["scroll"] as? [String: Any])
        XCTAssertEqual(scroll["speed"] as? Double, 8)
        XCTAssertEqual(scroll["step"] as? Double, 55, "inherited settings are written as the global value")
    }

    // MARK: - CLI

    func testCLIScrollEditExtendsPartialOverrides() {
        var dict: [String: Any] = ["path": "/Applications/CLI.app", "scrollMode": "custom", "overrides": ["speed"]]
        CLIAppEntryEditor.apply(12.0, keyPath: "scroll.step", to: &dict)
        XCTAssertEqual(dict["overrides"] as? [String], ["speed", "step"])
    }

    func testCLIScrollEditLeavesInheritEntryInherited() {
        var dict: [String: Any] = ["path": "/Applications/CLI.app", "scrollMode": "inherit", "overrides": [String]()]
        CLIAppEntryEditor.apply(12.0, keyPath: "scroll.step", to: &dict)
        XCTAssertEqual(dict["overrides"] as? [String], [])
    }

    func testCLIInheritClearsOverrides() {
        var dict: [String: Any] = ["path": "/Applications/CLI.app", "scrollMode": "custom", "overrides": ["speed"]]
        CLIAppEntryEditor.apply("inherit", keyPath: "scrollMode", to: &dict)
        XCTAssertEqual(dict["overrides"] as? [String], [])
    }

    func testCLIOverridesSettingValidatesAndSyncsScrollMode() throws {
        guard case let .success(canonical) = CLIAppEntryEditor.validate(.json(["step", "speed", "step"]), keyPath: "overrides") else {
            return XCTFail("overrides should accept setting names")
        }
        XCTAssertEqual(canonical as? [String], ["speed", "step"])
        if case .success = CLIAppEntryEditor.validate(.json(["bogus"]), keyPath: "overrides") {
            XCTFail("unknown setting names must be rejected")
        }

        var dict: [String: Any] = ["path": "/Applications/CLI.app", "scrollMode": "inherit"]
        CLIAppEntryEditor.apply(canonical, keyPath: "overrides", to: &dict)
        XCTAssertEqual(dict["scrollMode"] as? String, "custom")
        let application = try CLIAppEntryEditor.decodeEntry(dict).get()
        XCTAssertEqual(application.overrides, [.speed, .step])

        CLIAppEntryEditor.apply([String](), keyPath: "overrides", to: &dict)
        XCTAssertEqual(dict["scrollMode"] as? String, "inherit")
        XCTAssertEqual(CLIAppEntryEditor.extract("overrides", from: dict) as? [String], [])
    }

    func testCLIExtractReportsWholeCustomEntryAsAllSettings() {
        let dict: [String: Any] = ["path": "/Applications/CLI.app", "scrollMode": "custom"]
        XCTAssertEqual((CLIAppEntryEditor.extract("overrides", from: dict) as? [String])?.count, ScrollSetting.allCases.count)
    }
}
