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

	/// Pop up button for choosing the interval of automatic update checks.
	private let checkIntervalButton = NSPopUpButton(frame: .zero, pullsDown: false)

	/// Switch for enabling notifications about new updates.
	private let notifySwitch = NSSwitch()

	/// The row of the notification setting, which only applies to automatic checks.
	private var notifyRow: SettingsRowView?

	/// Switch for showing Latest in the menu bar.
	private let menuBarSwitch = NSSwitch()

	/// Switch for opening the app at login.
	private var launchAtLoginSwitch: NSSwitch?

	/// Switch for updating apps using Homebrew.
	private let homebrewSwitch = NSSwitch()
	
	/// Switch for including apps with limited support in the app list.
	private let limitedSupportSwitch = NSSwitch()
	
	/// Switch for including apps without update information in the app list.
	private let unsupportedAppsSwitch = NSSwitch()
	
	/// The width of the settings form.
	private static let formWidth: CGFloat = 460
	
	override func loadView() {
		view = NSView()
	}

	override func viewDidLoad() {
		super.viewDidLoad()

		buildForm()
		updateSettings()

		// The settings window resizes to fit the contents of the tab
		view.layoutSubtreeIfNeeded()
		view.setFrameSize(view.fittingSize)
	}

	override func viewWillAppear() {
		super.viewWillAppear()

		// Login item state may have been changed in System Settings
		updateSettings()
	}
	
	
	// MARK: - Form
	
	/// Creates the sections of the settings form.
	private func buildForm() {
		let formStack = NSStackView(views: [automaticChecksSection(), updatingSection(), appListSection()])
		formStack.orientation = .vertical
		formStack.alignment = .leading
		formStack.spacing = 20
		formStack.translatesAutoresizingMaskIntoConstraints = false
		formStack.arrangedSubviews.forEach { section in
			section.widthAnchor.constraint(equalTo: formStack.widthAnchor).isActive = true
		}
		view.addSubview(formStack)
		
		let trailingConstraint = view.trailingAnchor.constraint(equalTo: formStack.trailingAnchor, constant: 20)
		let bottomConstraint = view.bottomAnchor.constraint(equalTo: formStack.bottomAnchor, constant: 20)
		
		NSLayoutConstraint.activate([
			formStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
			formStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
			formStack.widthAnchor.constraint(equalToConstant: Self.formWidth),
			trailingConstraint,
			bottomConstraint
		])
		
		// Allow the window to animate between tabs
		animatingTrailingConstraint = trailingConstraint
		animatingBottomConstraint = bottomConstraint
	}
	
	/// The section for automatic update checks.
	private func automaticChecksSection() -> SettingsSectionView {
		UpdateCheckSettings.CheckInterval.allCases.forEach { interval in
			checkIntervalButton.addItem(withTitle: interval.displayName)
			checkIntervalButton.lastItem?.tag = interval.rawValue
		}
		checkIntervalButton.target = self
		checkIntervalButton.action = #selector(changeCheckInterval(_:))
		
		notifySwitch.target = self
		notifySwitch.action = #selector(toggleNotifications(_:))
		
		let notifyRow = SettingsRowView(title: NSLocalizedString("NotifyAboutNewUpdatesSetting", comment: "Checkbox in settings to enable notifications about newly found updates."), control: notifySwitch)
		self.notifyRow = notifyRow
		
		menuBarSwitch.target = self
		menuBarSwitch.action = #selector(toggleMenuBarExtra(_:))
		
		var rows = [
			SettingsRowView(title: NSLocalizedString("CheckIntervalSetting", comment: "Title of the setting for automatic update checks, next to a menu of intervals like 'Every Day'."), control: checkIntervalButton),
			notifyRow,
			SettingsRowView(title: NSLocalizedString("ShowInMenuBarSetting", comment: "Switch in settings to show Latest in the menu bar."),
							description: NSLocalizedString("ShowInMenuBarDescription", comment: "Description of the setting to show Latest in the menu bar."),
							control: menuBarSwitch)
		]
		
		if #available(macOS 13.0, *) {
			let launchAtLoginSwitch = NSSwitch()
			launchAtLoginSwitch.target = self
			launchAtLoginSwitch.action = #selector(toggleLaunchAtLogin(_:))
			self.launchAtLoginSwitch = launchAtLoginSwitch
			
			rows.append(SettingsRowView(title: NSLocalizedString("LaunchAtLoginSetting", comment: "Checkbox in settings to open the app when the user logs in."), control: launchAtLoginSwitch))
		}
		
		return SettingsSectionView(title: NSLocalizedString("AutomaticChecksSettingsSection", comment: "Title of the settings section for automatic update checks."),
								   rows: rows,
								   footnote: NSLocalizedString("AutomaticChecksDescription", comment: "Description of automatic update checks in settings."))
	}
	
	/// The section for settings about how apps are updated.
	private func updatingSection() -> SettingsSectionView {
		homebrewSwitch.target = self
		homebrewSwitch.action = #selector(toggleHomebrewUpdates(_:))
		
		let row = SettingsRowView(title: NSLocalizedString("UpdateAppsUsingHomebrewSetting", comment: "Checkbox in settings to update apps that were installed using Homebrew by running Homebrew."),
								  description: NSLocalizedString("UpdateAppsUsingHomebrewDescription", comment: "Description of the setting for updating apps using Homebrew."),
								  control: homebrewSwitch)
		
		return SettingsSectionView(title: NSLocalizedString("UpdatingSettingsSection", comment: "Title of the settings section about how apps are updated."), rows: [row])
	}
	
	/// The section for settings about which apps are listed.
	private func appListSection() -> SettingsSectionView {
		limitedSupportSwitch.target = self
		limitedSupportSwitch.action = #selector(toggleAppsWithLimitedSupport(_:))
		
		unsupportedAppsSwitch.target = self
		unsupportedAppsSwitch.action = #selector(toggleUnsupportedApps(_:))
		
		let rows = [
			SettingsRowView(title: NSLocalizedString("IncludeAppsWithLimitedSupportSetting", comment: "Switch in settings to include apps with limited support in the app list."),
							description: NSLocalizedString("IncludeAppsWithLimitedSupportDescription", comment: "Description of the setting to include apps with limited support in the app list."),
							control: limitedSupportSwitch),
			SettingsRowView(title: NSLocalizedString("IncludeUnsupportedAppsSetting", comment: "Switch in settings to include apps without update information in the app list."),
							description: NSLocalizedString("IncludeUnsupportedAppsDescription", comment: "Description of the setting to include apps without update information in the app list."),
							control: unsupportedAppsSwitch)
		]
		
		return SettingsSectionView(title: NSLocalizedString("AppListSettingsSection", comment: "Title of the settings section about which apps are shown in the app list."), rows: rows)
	}
	

	// MARK: - Updating Settings

	/// Updates controls with the current settings.
	private func updateSettings() {
		let settings = UpdateCheckSettings.shared
		checkIntervalButton.selectItem(withTag: settings.checkInterval.rawValue)

		notifySwitch.state = settings.notifyAboutNewUpdates ? .on : .off
		notifySwitch.isEnabled = settings.automaticallyChecksForUpdates
		notifyRow?.isEnabled = settings.automaticallyChecksForUpdates
		homebrewSwitch.state = settings.updatesAppsUsingHomebrew ? .on : .off
		menuBarSwitch.state = settings.showsMenuBarExtra ? .on : .off
		
		limitedSupportSwitch.state = AppListSettings.shared.includeAppsWithLimitedSupport ? .on : .off
		unsupportedAppsSwitch.state = AppListSettings.shared.includeUnsupportedApps ? .on : .off

		if #available(macOS 13.0, *) {
			launchAtLoginSwitch?.state = SMAppService.mainApp.status == .enabled ? .on : .off
		}
	}

	@objc private func changeCheckInterval(_ sender: NSPopUpButton) {
		guard let interval = UpdateCheckSettings.CheckInterval(rawValue: sender.selectedTag()) else { return }
		UpdateCheckSettings.shared.checkInterval = interval
		updateSettings()
	}

	@objc private func toggleNotifications(_ sender: NSSwitch) {
		UpdateCheckSettings.shared.notifyAboutNewUpdates = sender.state == .on
	}

	@objc private func toggleMenuBarExtra(_ sender: NSSwitch) {
		UpdateCheckSettings.shared.showsMenuBarExtra = sender.state == .on
	}

	@objc private func toggleHomebrewUpdates(_ sender: NSSwitch) {
		UpdateCheckSettings.shared.updatesAppsUsingHomebrew = sender.state == .on

		// Update actions are determined while checking for updates
		UpdateCheckCoordinator.shared.run()
	}
	
	@objc private func toggleAppsWithLimitedSupport(_ sender: NSSwitch) {
		AppListSettings.shared.includeAppsWithLimitedSupport = sender.state == .on
	}
	
	@objc private func toggleUnsupportedApps(_ sender: NSSwitch) {
		AppListSettings.shared.includeUnsupportedApps = sender.state == .on
	}

	@available(macOS 13.0, *)
	@objc private func toggleLaunchAtLogin(_ sender: NSSwitch) {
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

		updateSettings()
	}

}
