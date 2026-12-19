//
//  GeneralSettingsViewController.swift
//  Latest
//
//  Created by Max Langer on 27.12.24.
//  Copyright © 2024 Max Langer. All rights reserved.
//

import AppKit
import ServiceManagement

/// Controller for settings of the General tab.
class GeneralSettingsViewController: SettingsTabItemViewController {

	/// The grid containing all settings.
	@IBOutlet weak var gridView: NSGridView!

	/// Pop up button for choosing the interval of automatic update checks.
	private var checkIntervalButton: NSPopUpButton!

	/// Check box for enabling notifications about new updates.
	private var notifyCheckbox: NSButton!

	/// Check box for opening the app at login.
	private var launchAtLoginCheckbox: NSButton?

	override func viewDidLoad() {
		super.viewDidLoad()

		addUpdateCheckSettings()
		updateUpdateCheckSettings()

		// The settings window resizes to fit the contents of the tab
		view.layoutSubtreeIfNeeded()
		view.setFrameSize(view.fittingSize)
	}

	override func viewWillAppear() {
		super.viewWillAppear()

		// Login item state may have been changed in System Settings
		updateUpdateCheckSettings()
	}


	// MARK: - App List

	/// Whether apps with limited support should be included in the app list.
	@objc var includeAppsWithLimitedSupport: Bool {
		get {
			AppListSettings.shared.includeAppsWithLimitedSupport
		}
		set {
			AppListSettings.shared.includeAppsWithLimitedSupport = newValue
		}
	}

	/// Whether apps with no support should be included in the app list.
	@objc var includeUnsupportedApps: Bool {
		get {
			AppListSettings.shared.includeUnsupportedApps
		}
		set {
			AppListSettings.shared.includeUnsupportedApps = newValue
		}
	}


	// MARK: - Update Checks

	/// Adds controls for automatic update checks to the settings grid.
	private func addUpdateCheckSettings() {
		// Interval
		let label = NSTextField(labelWithString: NSLocalizedString("CheckForUpdatesSettingLabel", comment: "Label of the setting for automatic update checks, followed by a menu of intervals like 'Every Day'."))
		checkIntervalButton = NSPopUpButton(frame: .zero, pullsDown: false)
		UpdateCheckSettings.CheckInterval.allCases.forEach { interval in
			checkIntervalButton.addItem(withTitle: interval.displayName)
			checkIntervalButton.lastItem?.tag = interval.rawValue
		}
		checkIntervalButton.target = self
		checkIntervalButton.action = #selector(changeCheckInterval(_:))

		let intervalRow = gridView.addRow(with: [label, checkIntervalButton])
		intervalRow.topPadding = 16

		// Description
		let description = NSTextField(wrappingLabelWithString: NSLocalizedString("AutomaticChecksDescription", comment: "Description of automatic update checks in settings."))
		description.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
		description.textColor = .secondaryLabelColor
		description.preferredMaxLayoutWidth = 330
		_ = gridView.addRow(with: [NSGridCell.emptyContentView, description])

		// Notifications
		notifyCheckbox = NSButton(checkboxWithTitle: NSLocalizedString("NotifyAboutNewUpdatesSetting", comment: "Checkbox in settings to enable notifications about newly found updates."), target: self, action: #selector(toggleNotifications(_:)))
		let notifyRow = gridView.addRow(with: [NSGridCell.emptyContentView, notifyCheckbox])
		notifyRow.topPadding = 4

		// Login item
		if #available(macOS 13.0, *) {
			let checkbox = NSButton(checkboxWithTitle: NSLocalizedString("LaunchAtLoginSetting", comment: "Checkbox in settings to open the app when the user logs in."), target: self, action: #selector(toggleLaunchAtLogin(_:)))
			_ = gridView.addRow(with: [NSGridCell.emptyContentView, checkbox])
			launchAtLoginCheckbox = checkbox
		}

		// Align new controls with the leading edge of the content column
		let addedViews: [NSView?] = [checkIntervalButton, description, notifyCheckbox, launchAtLoginCheckbox]
		addedViews.compactMap { $0 }.forEach { view in
			gridView.cell(for: view)?.xPlacement = .leading
		}
	}

	/// Updates controls with the current settings.
	private func updateUpdateCheckSettings() {
		let settings = UpdateCheckSettings.shared
		checkIntervalButton.selectItem(withTag: settings.checkInterval.rawValue)

		notifyCheckbox.state = settings.notifyAboutNewUpdates ? .on : .off
		notifyCheckbox.isEnabled = settings.automaticallyChecksForUpdates

		if #available(macOS 13.0, *) {
			launchAtLoginCheckbox?.state = SMAppService.mainApp.status == .enabled ? .on : .off
		}
	}

	@objc private func changeCheckInterval(_ sender: NSPopUpButton) {
		guard let interval = UpdateCheckSettings.CheckInterval(rawValue: sender.selectedTag()) else { return }
		UpdateCheckSettings.shared.checkInterval = interval
		updateUpdateCheckSettings()
	}

	@objc private func toggleNotifications(_ sender: NSButton) {
		UpdateCheckSettings.shared.notifyAboutNewUpdates = sender.state == .on
	}

	@available(macOS 13.0, *)
	@objc private func toggleLaunchAtLogin(_ sender: NSButton) {
		let service = SMAppService.mainApp

		do {
			if sender.state == .on {
				try service.register()
			} else {
				try service.unregister()
			}
		} catch {
			_ = NSApplication.shared.presentError(error)
		}

		// The user may need to approve the login item in System Settings
		if service.status == .requiresApproval {
			SMAppService.openSystemSettingsLoginItems()
		}

		updateUpdateCheckSettings()
	}

}
