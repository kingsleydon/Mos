//
//  InputBypass.swift
//  Mos
//  例外设备的停用 / 白名单: 判断 Mos 是否应完全忽略某个鼠标事件
//  (应用维度由 Application.scrollMode / buttonMode 处理, 这里只看设备)
//

import Cocoa

enum InputBypass {

    /// Mos 是否应忽略该鼠标事件 (来自停用的设备, 或设备白名单下未列出的设备).
    /// 键盘事件不在设备列表中, 不应调用此方法, 否则设备白名单会屏蔽键盘.
    static func shouldBypassPointingEvent(_ event: CGEvent) -> Bool {
        let options = Options.shared.device
        // 未配置任何设备时不做识别 (此时白名单也不命中任何设备, 与 getTargetDevice 一致)
        guard options.devices.count > 0 else { return false }
        let device = ScrollUtils.shared.getTargetDevice(from: event)
        return !ScrollPolicyResolver.isDeviceActive(device, deviceAllowlist: options.allowlist)
    }
}

/// 按下时被忽略的鼠标按键, 其抬起也一并忽略 (按 按键/来源设备 配对), 避免已按下的绑定卡住.
class BypassedPressTracker {

    private struct Press: Hashable {
        let button: Int64
        let sender: UInt64
    }
    private var presses = Set<Press>()

    private func press(for event: CGEvent, type: CGEventType) -> Press? {
        switch type {
        case .otherMouseDown, .otherMouseUp:
            // 无底层 HID 事件 (合成 / 远程) 时以来源进程区分, 避免不同来源共用一条记录
            let sender = PointingDeviceRegistry.shared.senderID(of: event)
                ?? (1 << 48 | UInt64(UInt32(truncatingIfNeeded: event.getIntegerValueField(.eventSourceUnixProcessID))))
            return Press(button: event.getIntegerValueField(.mouseEventButtonNumber), sender: sender)
        default:
            return nil
        }
    }

    /// 是否忽略该事件 (只处理 otherMouseDown / otherMouseUp, 其余一律返回 false)
    func shouldBypass(_ event: CGEvent, type: CGEventType) -> Bool {
        guard let press = press(for: event, type: type) else { return false }
        if type == .otherMouseUp {
            return presses.remove(press) != nil
        }
        guard InputBypass.shouldBypassPointingEvent(event) else { return false }
        presses.insert(press)
        return true
    }

    func reset() {
        presses.removeAll()
    }
}
