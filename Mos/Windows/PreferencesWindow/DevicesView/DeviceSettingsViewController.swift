//
//  DeviceSettingsViewController.swift
//  Mos
//  单个例外设备的设定弹窗: 每个设定项可选择沿用 (全局 / 应用) 或单独覆盖
//

import Cocoa

final class DeviceSettingsViewController: NSViewController {

    private let device: ScrollDevice
    var onChange: (() -> Void)?

    private let nameField = NSTextField()
    private let enabledCheckBox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private var overrideCheckBoxes: [DeviceScrollSetting: NSButton] = [:]
    private var valueControls: [DeviceScrollSetting: NSControl] = [:]
    private var valueLabels: [DeviceScrollSetting: NSTextField] = [:]

    /// 与滚动面板滑块范围一致
    private static let sliderRanges: [DeviceScrollSetting: ClosedRange<Double>] = [
        .step: 0.01...100,
        .speed: 1...10,
        .duration: 1...5,
    ]

    init(device: ScrollDevice) {
        self.device = device
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)

        // 名称 (可自定义)
        nameField.stringValue = device.displayName ?? ""
        nameField.placeholderString = device.name.isEmpty ? device.identity : device.name
        nameField.target = self
        nameField.action = #selector(nameChanged(_:))
        nameField.widthAnchor.constraint(equalToConstant: 260).isActive = true
        let identity = NSTextField(labelWithString: device.identity)
        identity.textColor = .secondaryLabelColor
        identity.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        stack.addArrangedSubview(row(nameField, identity))

        enabledCheckBox.title = NSLocalizedString("overridesEnableDeviceTooltip", comment: "")
        enabledCheckBox.target = self
        enabledCheckBox.action = #selector(enabledChanged(_:))
        stack.addArrangedSubview(enabledCheckBox)
        stack.addArrangedSubview(separator())

        let grid = NSGridView()
        grid.rowSpacing = 6
        grid.columnSpacing = 10
        for setting in DeviceScrollSetting.allCases {
            let overrideBox = NSButton(checkboxWithTitle: setting.localizedName, target: self, action: #selector(overrideChanged(_:)))
            overrideBox.toolTip = NSLocalizedString("scrollSettingInheritedTooltip", comment: "")
            overrideCheckBoxes[setting] = overrideBox

            let control: NSControl
            let valueLabel = NSTextField(labelWithString: "")
            valueLabel.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
            valueLabel.alignment = .right
            valueLabel.widthAnchor.constraint(equalToConstant: 44).isActive = true
            if let range = DeviceSettingsViewController.sliderRanges[setting] {
                let slider = NSSlider(value: range.lowerBound, minValue: range.lowerBound, maxValue: range.upperBound,
                                      target: self, action: #selector(valueChanged(_:)))
                slider.controlSize = .small
                slider.isContinuous = true
                slider.widthAnchor.constraint(equalToConstant: 150).isActive = true
                control = slider
            } else {
                control = NSButton(checkboxWithTitle: NSLocalizedString("overridesSummaryValueOn", comment: ""),
                                   target: self, action: #selector(valueChanged(_:)))
            }
            control.tag = DeviceScrollSetting.allCases.firstIndex(of: setting)!
            overrideBox.tag = control.tag
            valueControls[setting] = control
            valueLabels[setting] = valueLabel
            grid.addRow(with: [overrideBox, control, valueLabel])
        }
        stack.addArrangedSubview(grid)
        stack.addArrangedSubview(separator())

        let note = NSTextField(wrappingLabelWithString: NSLocalizedString("deviceHotkeysFollowGlobalNote", comment: ""))
        note.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 300
        stack.addArrangedSubview(note)

        let reset = NSButton(title: NSLocalizedString("resetToGlobalSettings", comment: ""), target: self, action: #selector(resetToGlobal(_:)))
        reset.controlSize = .small
        reset.bezelStyle = .rounded
        stack.addArrangedSubview(reset)

        view = stack
        refresh()
    }

    private func row(_ views: NSView...) -> NSStackView {
        let row = NSStackView(views: views)
        row.orientation = .horizontal
        row.spacing = 8
        return row
    }

    private func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.widthAnchor.constraint(equalToConstant: 300).isActive = true
        return box
    }

    private func setting(for sender: NSControl) -> DeviceScrollSetting? {
        let all = DeviceScrollSetting.allCases
        return all.indices.contains(sender.tag) ? all[sender.tag] : nil
    }

    /// 刷新界面: 未覆盖的设定项显示全局值并置灰
    private func refresh() {
        enabledCheckBox.state = device.disabled ? .off : .on
        let global = Options.shared.scroll
        for setting in DeviceScrollSetting.allCases {
            let overridden = device.isOverridden(setting)
            let source = overridden ? device.scroll : global
            overrideCheckBoxes[setting]?.state = overridden ? .on : .off
            overrideCheckBoxes[setting]?.isEnabled = !device.disabled
            let control = valueControls[setting]
            control?.isEnabled = overridden && !device.disabled
            switch setting {
            case .smooth:
                (control as? NSButton)?.state = source.smooth ? .on : .off
            case .reverse:
                (control as? NSButton)?.state = source.reverse ? .on : .off
            case .step:
                control?.doubleValue = source.step
            case .speed:
                control?.doubleValue = source.speed
            case .duration:
                control?.doubleValue = source.duration
            }
            if control is NSSlider {
                valueLabels[setting]?.stringValue = String(format: "%.2f", control?.doubleValue ?? 0)
            }
            valueLabels[setting]?.textColor = overridden ? .labelColor : .tertiaryLabelColor
        }
    }

    private func changed() {
        refresh()
        onChange?()
    }

    // MARK: - Actions

    @objc private func nameChanged(_ sender: NSTextField) {
        device.displayName = sender.stringValue
        onChange?()
    }

    @objc private func enabledChanged(_ sender: NSButton) {
        device.disabled = sender.state == .off
        changed()
    }

    @objc private func overrideChanged(_ sender: NSButton) {
        guard let setting = setting(for: sender) else { return }
        if sender.state == .on {
            device.beginOverriding(setting)
        } else {
            device.inherit(setting)
        }
        changed()
    }

    @objc private func valueChanged(_ sender: NSControl) {
        guard let setting = setting(for: sender), device.isOverridden(setting) else { return }
        switch setting {
        case .smooth:
            device.scroll.smooth = (sender as? NSButton)?.state == .on
        case .reverse:
            device.scroll.reverse = (sender as? NSButton)?.state == .on
        case .step:
            device.scroll.step = sender.doubleValue
        case .speed:
            device.scroll.speed = sender.doubleValue
        case .duration:
            device.scroll.duration = sender.doubleValue
        }
        changed()
    }

    @objc private func resetToGlobal(_ sender: Any?) {
        device.overrides = []
        changed()
    }
}
