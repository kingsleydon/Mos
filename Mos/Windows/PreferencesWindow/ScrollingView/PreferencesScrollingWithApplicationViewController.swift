//
//  PreferencesScrollingWithApplicationViewController.swift
//  Mos
//  滚动窗口容器 (例外应用 / 例外设备)
//  Created by Caldis on 31/10/2019.
//  Copyright © 2019 Caldis. All rights reserved.
//

import Cocoa

class PreferencesScrollingWithApplicationViewController: NSViewController, ScrollOptionsContextProviding {

    // Parent view
    private var parentTableView: NSTableView?
    private var parentTableRow: Int!
    // Target application / device
    var currentTargetApplication: Application?
    var currentTargetDevice: ScrollDevice?
    private var currentContentViewController: PreferencesScrollingViewController?
    // 关闭回调 (供列表刷新覆盖摘要)
    var onClose: (() -> Void)?
    // UI Elements
    @IBOutlet weak var currentTargetApplicationIcon: NSImageView!
    @IBOutlet weak var currentTargetApplicationName: NSTextField!
    @IBOutlet weak var inheritGlobalSettingCheckBox: NSButton!
    // 在此应用 / 设备上启用 Mos (代码创建, 插在名称与继承开关之间)
    private let enabledCheckBox = NSButton(checkboxWithTitle: NSLocalizedString("overridesEnabledCheckbox", comment: "Checkbox in the app or device exception popover that turns Mos on or off there"), target: nil, action: nil)

    override func viewDidLoad() {
        // 初始化显示内容
        if let device = currentTargetDevice {
            currentTargetApplicationIcon.image = PreferencesDevicesViewController.deviceIcon()
            currentTargetApplicationIcon.toolTip = device.identity
            currentTargetApplicationName.stringValue = device.getName()
        } else {
            currentTargetApplicationIcon.image = currentTargetApplication?.getIcon()
            currentTargetApplicationIcon.toolTip = currentTargetApplication?.path
            currentTargetApplicationName.stringValue = currentTargetApplication?.getName() ?? ""
        }
        // 部分设定项被覆盖时显示为混合状态
        inheritGlobalSettingCheckBox.allowsMixedState = true
        setupEnabledCheckBox()
        // 读取设置
        syncViewWithOptions()
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        onClose?()
    }

    override func prepare(for segue: NSStoryboardSegue, sender: Any?) {
        currentContentViewController = (segue.destinationController as! PreferencesScrollingViewController)
        if let vaildContentViewController = currentContentViewController {
            vaildContentViewController.currentTargetApplication = currentTargetApplication
            vaildContentViewController.currentTargetDevice = currentTargetDevice
            vaildContentViewController.onOptionsChanged = { [weak self] in
                self?.syncViewWithOptions()
            }
        }
    }

    public func updateTargetApplication(with target: Application?) {
        currentTargetApplication = target
        if let vaildContentViewController = currentContentViewController, let validTargetApplication = currentTargetApplication {
            vaildContentViewController.currentTargetApplication = validTargetApplication
        }
    }
    public func updateTargetDevice(with target: ScrollDevice?) {
        currentTargetDevice = target
        if let vaildContentViewController = currentContentViewController, let validTargetDevice = currentTargetDevice {
            vaildContentViewController.currentTargetDevice = validTargetDevice
        }
    }
    public func updateParentData(with target: NSTableView, for row: Int) {
        parentTableView = target
        parentTableRow = row
    }

    // 名称
    @IBAction func currentTargetApplicationNameChange(_ sender: NSTextField) {
        let name = sender.stringValue
        if let device = currentTargetDevice {
            // 设备允许清空名称, 回到 IORegistry 中的产品名
            device.displayName = name
            reloadParentRow()
            return
        }
        if name.count > 0 {
            currentTargetApplication?.displayName = name
            reloadParentRow()
        }
    }

    private func setupEnabledCheckBox() {
        guard let inherit = inheritGlobalSettingCheckBox, let header = inherit.superview,
              let name = currentTargetApplicationName else { return }
        enabledCheckBox.controlSize = inherit.controlSize
        enabledCheckBox.font = inherit.font
        enabledCheckBox.imagePosition = inherit.imagePosition
        enabledCheckBox.target = self
        enabledCheckBox.action = #selector(enabledClick(_:))
        enabledCheckBox.toolTip = currentTargetDevice != nil
            ? NSLocalizedString("overridesEnableDeviceTooltip", comment: "")
            : NSLocalizedString("overridesEnableApplicationTooltip", comment: "Tooltip on the checkbox that turns Mos on or off for an app")
        enabledCheckBox.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(enabledCheckBox)
        // 原布局: 继承开关紧跟名称; 改为 名称 → 启用 → 继承
        header.constraints
            .filter { ($0.firstItem === inherit && $0.firstAttribute == .leading) || ($0.secondItem === inherit && $0.secondAttribute == .leading) }
            .forEach { $0.isActive = false }
        NSLayoutConstraint.activate([
            enabledCheckBox.leadingAnchor.constraint(equalTo: name.trailingAnchor, constant: 12),
            inherit.leadingAnchor.constraint(equalTo: enabledCheckBox.trailingAnchor, constant: 12),
            enabledCheckBox.centerYAnchor.constraint(equalTo: inherit.centerYAnchor),
        ])
    }

    @objc private func enabledClick(_ sender: NSButton) {
        currentScrollProfile?.disabled = sender.state == .off
        // 内容页同步后经 onOptionsChanged 回调 syncViewWithOptions
        currentContentViewController?.syncViewWithOptions()
        reloadParentRow()
    }

    private func reloadParentRow() {
        if let validParentTableView = parentTableView, let validParentTableRow = parentTableRow {
            validParentTableView.reloadData(forRowIndexes: [validParentTableRow], columnIndexes: IndexSet(integersIn: 0..<validParentTableView.numberOfColumns))
        }
    }

    // 继承: 覆盖即与全局不同的设定项; 点击恢复全部继承 (全部继承时不可点击)
    // Logi divert 用量同步由 LogiUsageBootstrap 的 Options 订阅自动完成 (overrides didSet → .application)
    @IBAction func inheritGlobalSettingClick(_ sender: NSButton) {
        // 与内容页的 "恢复为全局设定" 同一动作; 内容页同步后回调 syncViewWithOptions
        currentContentViewController?.resetToDefaultClick(sender)
    }
}

/**
 * 工具函数
 **/
extension PreferencesScrollingWithApplicationViewController {
    // 同步界面与设置
    func syncViewWithOptions() {
        // 继承: 全部继承 / 部分设定与全局不同
        guard let profile = currentScrollProfile else {
            inheritGlobalSettingCheckBox?.state = .off
            enabledCheckBox.isHidden = true
            return
        }
        enabledCheckBox.isHidden = false
        enabledCheckBox.state = profile.disabled ? .off : .on
        let isInheritingAll = profile.differingSettings().isEmpty
        inheritGlobalSettingCheckBox?.state = isInheritingAll ? .on : .mixed
        inheritGlobalSettingCheckBox?.isEnabled = !isInheritingAll && !profile.disabled
    }
}
