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
            return
        }
        let isInheritingAll = profile.differingSettings().isEmpty
        inheritGlobalSettingCheckBox?.state = isInheritingAll ? .on : .mixed
        inheritGlobalSettingCheckBox?.isEnabled = !isInheritingAll
    }
}
