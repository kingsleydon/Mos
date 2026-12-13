//
//  PreferencesDevicesViewController.swift
//  Mos
//  例外设备面板: 按鼠标停用 Mos, 或单独覆盖部分滚动设定
//

import Cocoa

class PreferencesDevicesViewController: NSViewController {

    static let identifier = "devices"

    private let allowlistCheckBox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let scrollView = NSScrollView()
    private let tableView = NSTableView()
    private let emptyStack = NSStackView()
    private let addButton = NSButton()
    private let removeButton = NSButton()

    private var devices: [ScrollDevice] {
        return Options.shared.device.devices.allElements
    }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 450, height: 321))
        title = NSLocalizedString("overridesDevicesSegment", comment: "Devices preferences tab")
        buildLayout()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        reload()
    }

    private func buildLayout() {
        view.translatesAutoresizingMaskIntoConstraints = false

        // 白名单
        allowlistCheckBox.title = NSLocalizedString("deviceAllowlistModeTitle", comment: "Device allowlist checkbox")
        allowlistCheckBox.toolTip = NSLocalizedString("overridesDeviceAllowlistHint", comment: "")
        allowlistCheckBox.target = self
        allowlistCheckBox.action = #selector(allowlistChanged(_:))
        allowlistCheckBox.controlSize = .small
        allowlistCheckBox.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)

        // 列表
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("deviceCell"))
        column.title = NSLocalizedString("overridesDeviceColumn", comment: "")
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = 44
        tableView.intercellSpacing = NSSize(width: 0, height: 2)
        tableView.backgroundColor = .clear
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        tableView.dataSource = self
        tableView.delegate = self
        tableView.doubleAction = #selector(editClickedRow(_:))
        tableView.target = self
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        // 空状态
        let emptyTitle = NSTextField(labelWithString: NSLocalizedString("overridesNoDeviceTitle", comment: ""))
        emptyTitle.font = NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)
        emptyTitle.textColor = .secondaryLabelColor
        let emptyDescription = NSTextField(labelWithString: NSLocalizedString("overridesNoDeviceDescription", comment: ""))
        emptyDescription.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        emptyDescription.textColor = .tertiaryLabelColor
        emptyStack.orientation = .vertical
        emptyStack.spacing = 4
        emptyStack.addArrangedSubview(emptyTitle)
        emptyStack.addArrangedSubview(emptyDescription)

        // 添加 / 移除
        configureBarButton(addButton, imageName: NSImage.addTemplateName, action: #selector(showAddMenu(_:)))
        addButton.toolTip = NSLocalizedString("overridesAddDevice", comment: "")
        configureBarButton(removeButton, imageName: NSImage.removeTemplateName, action: #selector(removeSelected(_:)))

        let note = NSTextField(labelWithString: NSLocalizedString("deviceHotkeysFollowGlobalNote", comment: ""))
        note.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize - 1)
        note.textColor = .tertiaryLabelColor
        note.lineBreakMode = .byTruncatingTail
        note.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        for subview in [allowlistCheckBox, scrollView, emptyStack, addButton, removeButton, note] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(subview)
        }

        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: 450),
            view.heightAnchor.constraint(equalToConstant: 321),

            allowlistCheckBox.topAnchor.constraint(equalTo: view.topAnchor, constant: PANEL_PADDING + 12),
            allowlistCheckBox.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            allowlistCheckBox.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20),

            scrollView.topAnchor.constraint(equalTo: allowlistCheckBox.bottomAnchor, constant: 10),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            scrollView.bottomAnchor.constraint(equalTo: addButton.topAnchor, constant: -8),

            emptyStack.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyStack.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),

            addButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            addButton.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -12),
            removeButton.leadingAnchor.constraint(equalTo: addButton.trailingAnchor, constant: 4),
            removeButton.centerYAnchor.constraint(equalTo: addButton.centerYAnchor),

            note.leadingAnchor.constraint(equalTo: removeButton.trailingAnchor, constant: 12),
            note.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -16),
            note.centerYAnchor.constraint(equalTo: addButton.centerYAnchor),
        ])
    }

    private func configureBarButton(_ button: NSButton, imageName: NSImage.Name, action: Selector) {
        button.bezelStyle = .smallSquare
        button.image = NSImage(named: imageName)
        button.imagePosition = .imageOnly
        button.target = self
        button.action = action
        button.widthAnchor.constraint(equalToConstant: 24).isActive = true
        button.heightAnchor.constraint(equalToConstant: 22).isActive = true
    }

    func reload() {
        allowlistCheckBox.state = Options.shared.device.allowlist ? .on : .off
        tableView.reloadData()
        emptyStack.isHidden = !devices.isEmpty
        updateRemoveButton()
    }

    private func updateRemoveButton() {
        removeButton.isEnabled = tableView.selectedRow >= 0
    }

    // MARK: - Actions

    @objc private func allowlistChanged(_ sender: NSButton) {
        Options.shared.device.allowlist = sender.state == .on
        tableView.reloadData()
    }

    @objc private func showAddMenu(_ sender: NSButton) {
        let listed = Set(devices.map { $0.identity })
        var candidates = PointingDeviceRegistry.shared.connectedMice()
        // 最近滚动过的设备 (可能未被识别为鼠标, 如带触控板的键盘) 也列出
        if let last = PointingDeviceRegistry.shared.lastScrollDevice,
           !candidates.contains(where: { $0.identity == last.identity }) {
            candidates.insert(last, at: 0)
        }
        candidates.removeAll { listed.contains($0.identity) }

        let menu = NSMenu()
        if candidates.isEmpty {
            let item = NSMenuItem(title: NSLocalizedString("scrollDevicesNone", comment: ""), action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        for info in candidates {
            let title = info.name.isEmpty ? info.identity : "\(info.name)  (\(info.identity))"
            let item = NSMenuItem(title: title, action: #selector(addDevice(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = info
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc private func addDevice(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? PointingDeviceInfo else { return }
        Options.shared.device.devices.append(ScrollDevice(info: info))
        reload()
        if let row = devices.firstIndex(where: { $0.identity == info.identity }) {
            tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            showSettings(forRow: row)
        }
    }

    @objc private func removeSelected(_ sender: Any?) {
        let row = tableView.selectedRow
        guard row >= 0, row < devices.count else { return }
        dismissSettings()
        Options.shared.device.devices.remove(from: devices[row].identity)
        reload()
    }

    @objc private func enabledChanged(_ sender: NSButton) {
        let row = tableView.row(for: sender)
        guard row >= 0, row < devices.count else { return }
        devices[row].disabled = sender.state == .off
        reloadRow(row)
    }

    @objc private func editButtonClicked(_ sender: NSButton) {
        let row = tableView.row(for: sender)
        guard row >= 0 else { return }
        showSettings(forRow: row)
    }

    @objc private func editClickedRow(_ sender: Any?) {
        guard tableView.clickedRow >= 0 else { return }
        showSettings(forRow: tableView.clickedRow)
    }

    private func showSettings(forRow row: Int) {
        guard row < devices.count, let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: true) as? DeviceCellView else { return }
        dismissSettings()
        let device = devices[row]
        // 与例外应用共用同一滚动设定页 (按设定项继承; 热键行对设备不可编辑)
        let controller = Utils.instantiateControllerFromStoryboard(withIdentifier: PANEL_IDENTIFIER.scrollingWithApplication) as PreferencesScrollingWithApplicationViewController
        controller.updateTargetDevice(with: device)
        controller.updateParentData(with: tableView, for: row)
        controller.onClose = { [weak self] in
            guard let self = self, let index = self.devices.firstIndex(of: device) else { return }
            self.reloadRow(index)
        }
        presentAsPopover(controller, relativeTo: cell.editButton)
    }

    private func presentAsPopover(_ controller: NSViewController, relativeTo view: NSView) {
        present(controller, asPopoverRelativeTo: view.bounds, of: view, preferredEdge: .maxX, behavior: .transient)
    }

    static func deviceIcon() -> NSImage? {
        if #available(macOS 11.0, *), let image = NSImage(systemSymbolName: "computermouse", accessibilityDescription: nil) {
            return image.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 24, weight: .regular))
        }
        return NSImage(named: "SF.gauge")
    }

    private func dismissSettings() {
        presentedViewControllers?.forEach { dismiss($0) }
    }

    private func reloadRow(_ row: Int) {
        tableView.reloadData(forRowIndexes: IndexSet(integer: row), columnIndexes: IndexSet(integer: 0))
    }

    // MARK: - Summary

    static func summary(for device: ScrollDevice) -> String {
        if device.disabled {
            return NSLocalizedString("overridesSummaryDisabled", comment: "")
        }
        let differing = device.differingSettings()
        if differing.isEmpty {
            return NSLocalizedString("overridesSummaryNone", comment: "")
        }
        let format = NSLocalizedString("overridesSummaryItemFormat", comment: "")
        let items = ScrollSetting.allCases.filter { differing.contains($0) }.map { setting -> String in
            String(format: format, setting.localizedName, value(of: setting, in: device.scroll))
        }
        return items.joined(separator: NSLocalizedString("overridesSummarySeparator", comment: ""))
    }

    private static func value(of setting: ScrollSetting, in scroll: OPTIONS_SCROLL_DEFAULT) -> String {
        let on = NSLocalizedString("overridesSummaryValueOn", comment: "")
        let off = NSLocalizedString("overridesSummaryValueOff", comment: "")
        switch setting {
        case .smooth: return scroll.smooth ? on : off
        case .reverse: return scroll.reverse ? on : off
        case .step: return String(format: "%.2f", scroll.step)
        case .speed: return String(format: "%.2f", scroll.speed)
        case .duration: return String(format: "%.2f", scroll.duration)
        case .dash, .toggle, .block: return ""
        }
    }
}

// MARK: - Table

extension PreferencesDevicesViewController: NSTableViewDataSource, NSTableViewDelegate {

    func numberOfRows(in tableView: NSTableView) -> Int {
        return devices.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("DeviceCellView")
        let cell = (tableView.makeView(withIdentifier: identifier, owner: self) as? DeviceCellView) ?? {
            let created = DeviceCellView()
            created.identifier = identifier
            created.enabledCheckBox.target = self
            created.enabledCheckBox.action = #selector(enabledChanged(_:))
            created.editButton.target = self
            created.editButton.action = #selector(editButtonClicked(_:))
            return created
        }()
        let device = devices[row]
        cell.enabledCheckBox.state = device.disabled ? .off : .on
        cell.enabledCheckBox.toolTip = NSLocalizedString("overridesEnableDeviceTooltip", comment: "")
        cell.titleLabel.stringValue = device.getName()
        cell.subtitleLabel.stringValue = "\(device.identity)  ·  \(PreferencesDevicesViewController.summary(for: device))"
        cell.titleLabel.textColor = device.disabled ? .secondaryLabelColor : .labelColor
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateRemoveButton()
    }
}

final class DeviceCellView: NSTableCellView {
    let enabledCheckBox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let titleLabel = NSTextField(labelWithString: "")
    let subtitleLabel = NSTextField(labelWithString: "")
    let editButton = NSButton()

    init() {
        super.init(frame: .zero)
        titleLabel.font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        titleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail
        editButton.bezelStyle = .inline
        editButton.isBordered = false
        editButton.image = NSImage(named: NSImage.actionTemplateName)
        editButton.imagePosition = .imageOnly

        let texts = NSStackView(views: [titleLabel, subtitleLabel])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 1
        for subview in [enabledCheckBox, texts, editButton] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            addSubview(subview)
        }
        texts.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([
            enabledCheckBox.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            enabledCheckBox.centerYAnchor.constraint(equalTo: centerYAnchor),
            texts.leadingAnchor.constraint(equalTo: enabledCheckBox.trailingAnchor, constant: 6),
            texts.centerYAnchor.constraint(equalTo: centerYAnchor),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: editButton.leadingAnchor, constant: -8),
            editButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            editButton.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
