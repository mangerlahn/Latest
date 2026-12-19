//
//  MenuBarController.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import AppKit

/// Shows available updates in the menu bar, with a menu for updating apps without opening the main window.
///
/// While the menu bar extra is shown, Latest keeps running once its windows have been closed, and hides its Dock icon until a window is shown again.
final class MenuBarController: NSObject, Observer {

	let id = UUID()

	/// The shared instance of the menu bar controller.
	static let shared = MenuBarController()

	/// The maximum number of apps listed in the menu. All apps can be found in the main window.
	static let maximumNumberOfListedApps = 8

	/// The size of app icons in the menu.
	private static let iconSize = NSSize(width: 16, height: 16)

	/// The item in the menu bar, if shown.
	private(set) var statusItem: NSStatusItem?

	/// The menu of the status item.
	let menu = NSMenu()

	/// Whether the menu is currently open.
	private var isMenuOpen = false

	/// Observations of update checks, update progress and closing windows.
	private var observations = [NSObjectProtocol]()

	/// Whether the menu bar extra is shown.
	var isEnabled: Bool {
		UpdateCheckSettings.shared.showsMenuBarExtra
	}


	// MARK: - Setup

	/// Shows the menu bar extra if enabled, and keeps it up to date. Must be called on the main thread.
	func start() {
		dispatchPrecondition(condition: .onQueue(.main))

		menu.delegate = self
		menu.autoenablesItems = false

		UpdateCheckSettings.shared.add(self) { [weak self] in
			self?.settingsDidChange()
		}
		AppListSettings.shared.add(self) { [weak self] in
			self?.update()
		}
		UpdateCheckCoordinator.shared.appProvider.addObserver(self) { [weak self] _ in
			self?.update()
		}

		let center = NotificationCenter.default
		let names = [UpdateCheckCoordinator.didStartCheckingNotification, UpdateCheckCoordinator.didFinishCheckingNotification, UpdateQueue.didChangeNotification]
		observations = names.map { name in
			center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
				self?.update()
			}
		}

		observations.append(center.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] _ in
			// The window is still visible while it closes
			DispatchQueue.main.async {
				self?.windowDidClose()
			}
		})

		settingsDidChange()
	}

	/// Shows or hides the status item based on the user's settings.
	private func settingsDidChange() {
		if isEnabled, statusItem == nil {
			let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
			item.autosaveName = "LatestMenuBarExtra"
			item.menu = menu
			statusItem = item

			update()
		} else if !isEnabled, let statusItem {
			NSStatusBar.system.removeStatusItem(statusItem)
			self.statusItem = nil
		}
	}


	// MARK: - Status Item

	/// Updates the status item and, while it is open, the menu.
	private func update() {
		if let button = statusItem?.button {
			let count = UpdateStatusDescription.displayedUpdates.count
			let isUpdating = UpdateQueue.shared.numberOfUpdatingApps > 0

			// A dotted circle while apps are being updated, where available
			let image = (isUpdating ? NSImage(systemSymbolName: "arrow.down.circle.dotted", accessibilityDescription: Self.appName) : nil)
				?? NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: Self.appName)
			image?.isTemplate = true

			button.image = image
			button.title = count > 0 ? NumberFormatter.localizedString(from: count as NSNumber, number: .none) : ""
			button.imagePosition = count > 0 ? .imageLeading : .imageOnly
			button.toolTip = UpdateStatusDescription.summary(forNumberOfUpdates: count, includesLastCheck: false)
		}

		if isMenuOpen {
			updateMenu()
		}
	}

	/// The name of the app, as shown to the user.
	private static var appName: String {
		(Bundle.main.localizedInfoDictionary?[kCFBundleNameKey as String] ?? Bundle.main.infoDictionary?[kCFBundleNameKey as String]) as? String ?? "Latest"
	}


	// MARK: - Menu

	/// The item describing available updates and ongoing activity.
	private var statusMenuItem: NSMenuItem?

	/// The items of the listed apps.
	private var appMenuItems = [NSMenuItem]()

	/// The item updating all apps, or stopping ongoing updates.
	private var updateAllMenuItem: NSMenuItem?

	/// The item checking for updates.
	private var checkMenuItem: NSMenuItem?

	/// Apps listed in the menu, sorted by name.
	private var listedApps: [App] {
		let apps = UpdateStatusDescription.displayedUpdates.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
		return Array(apps.prefix(Self.maximumNumberOfListedApps))
	}

	/// Rebuilds the items of the menu.
	func rebuildMenu() {
		menu.removeAllItems()

		// What is going on
		let statusMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
		statusMenuItem.isEnabled = false
		menu.addItem(statusMenuItem)
		self.statusMenuItem = statusMenuItem

		// Apps with updates
		let apps = listedApps
		appMenuItems = apps.map { app in
			let item = NSMenuItem(title: app.name, action: #selector(showApp(_:)), keyEquivalent: "")
			item.target = self
			item.representedObject = app

			IconCache.shared.icon(for: app) { [weak item] icon in
				guard let image = icon.copy() as? NSImage else { return }
				image.size = Self.iconSize
				item?.image = image
			}

			return item
		}
		appMenuItems.forEach { menu.addItem($0) }

		let remainingCount = UpdateStatusDescription.displayedUpdates.count - apps.count
		if remainingCount > 0 {
			let format = NSLocalizedString("MoreAppsAction", comment: "Last item of the list of apps in the menu bar, if not all apps fit. Opens the main window. The placeholder is filled with the number of apps not listed, e.g. '3 More Apps'")
			let item = NSMenuItem(title: String.localizedStringWithFormat(format, remainingCount), action: #selector(openLatest(_:)), keyEquivalent: "")
			item.target = self
			item.image = Self.symbol(named: "ellipsis.circle")
			menu.addItem(item)
		}

		let updateAllMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
		updateAllMenuItem.target = self
		menu.addItem(updateAllMenuItem)
		self.updateAllMenuItem = updateAllMenuItem

		menu.addItem(.separator())

		let openItem = NSMenuItem(title: NSLocalizedString("OpenLatestAction", comment: "Menu bar item that opens the main window of Latest."), action: #selector(openLatest(_:)), keyEquivalent: "")
		openItem.target = self
		openItem.image = Self.symbol(named: "macwindow")
		menu.addItem(openItem)

		let checkMenuItem = NSMenuItem(title: NSLocalizedString("CheckForUpdatesAction", comment: "Menu bar item that checks all apps for updates."), action: #selector(checkForUpdates(_:)), keyEquivalent: "r")
		checkMenuItem.target = self
		checkMenuItem.image = Self.symbol(named: "arrow.clockwise")
		menu.addItem(checkMenuItem)
		self.checkMenuItem = checkMenuItem

		let settingsItem = NSMenuItem(title: NSLocalizedString("SettingsAction", comment: "Menu bar item that opens the settings of Latest."), action: #selector(openSettings(_:)), keyEquivalent: ",")
		settingsItem.target = self
		settingsItem.image = Self.symbol(named: "gearshape")
		menu.addItem(settingsItem)

		menu.addItem(.separator())

		let quitItem = NSMenuItem(title: NSLocalizedString("QuitLatestAction", comment: "Menu bar item that quits Latest."), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
		quitItem.target = NSApp
		menu.addItem(quitItem)

		updateMenuItems()
	}

	/// Updates the menu while it is open, keeping its items in place unless other apps are to be listed.
	private func updateMenu() {
		let listedIdentifiers = appMenuItems.compactMap { ($0.representedObject as? App)?.identifier }
		if listedIdentifiers != listedApps.map({ $0.identifier }) {
			rebuildMenu()
		} else {
			updateMenuItems()
		}
	}

	/// Updates titles and states of the menu items.
	private func updateMenuItems() {
		let appProvider = UpdateCheckCoordinator.shared.appProvider
		let displayedUpdates = UpdateStatusDescription.displayedUpdates

		statusMenuItem?.title = UpdateStatusDescription.summary(forNumberOfUpdates: displayedUpdates.count)

		// Show the current state of each listed app
		let currentApps = Dictionary(displayedUpdates.map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
		for item in appMenuItems {
			guard let listedApp = item.representedObject as? App else { continue }
			let app = currentApps[listedApp.identifier] ?? listedApp
			item.representedObject = app
			configure(item, for: app)
		}

		// Update All turns into Stop All while apps are being updated, like the button in the main window
		if let updateAllMenuItem {
			let readyCount = appProvider.appsReadyToUpdate.count
			let showsStopAction = readyCount == 0 && UpdateQueue.shared.numberOfUpdatingApps > 0

			if showsStopAction {
				updateAllMenuItem.title = NSLocalizedString("StopAllUpdatesAction", comment: "Action to stop all ongoing updates.")
				updateAllMenuItem.action = #selector(stopAllUpdates(_:))
				updateAllMenuItem.image = Self.symbol(named: "stop.circle")
			} else {
				let format = NSLocalizedString("UpdateAllToolTip", comment: "Tool tip of the Update All button. The placeholder is filled with the number of apps that will be updated.")
				updateAllMenuItem.title = String.localizedStringWithFormat(format, readyCount)
				updateAllMenuItem.action = #selector(updateAll(_:))
				updateAllMenuItem.image = Self.symbol(named: "arrow.down.circle")
			}

			updateAllMenuItem.isHidden = readyCount == 0 && !showsStopAction
		}

		checkMenuItem?.isEnabled = !UpdateCheckCoordinator.shared.isCheckingForUpdates
	}

	/// Returns the symbol with the given name for an action in the menu.
	///
	/// Since macOS 26, menus show icons next to actions, and some actions like quitting get one automatically. The other actions get one as well
	/// so that their titles line up. Earlier versions show no icons for actions.
	private static func symbol(named name: String) -> NSImage? {
		guard #available(macOS 26, *) else { return nil }
		return NSImage(systemSymbolName: name, accessibilityDescription: nil)
	}

	/// Shows the name of the given app and the state of its update in the given item.
	private func configure(_ item: NSMenuItem, for app: App) {
		let detail = UpdateStatusDescription.updateDescription(for: app)

		if #available(macOS 14.4, *) {
			item.title = app.name
			item.subtitle = detail
		} else {
			let title = NSMutableAttributedString(string: app.name, attributes: [.font: NSFont.menuFont(ofSize: 0)])
			if let detail {
				let detailAttributes: [NSAttributedString.Key: Any] = [
					.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular),
					.foregroundColor: NSColor.secondaryLabelColor
				]
				title.append(NSAttributedString(string: "  " + detail, attributes: detailAttributes))
			}
			item.attributedTitle = title
		}
	}


	// MARK: - Actions

	@objc private func showApp(_ sender: NSMenuItem) {
		guard let app = sender.representedObject as? App else { return }
		(NSApp.delegate as? AppDelegate)?.showMainWindow(selecting: app)
	}

	@objc private func openLatest(_ sender: NSMenuItem) {
		(NSApp.delegate as? AppDelegate)?.showMainWindow()
	}

	@objc private func updateAll(_ sender: NSMenuItem) {
		UpdateCheckCoordinator.shared.appProvider.updateAll()
	}

	@objc private func stopAllUpdates(_ sender: NSMenuItem) {
		UpdateQueue.shared.cancelAllOperations()
	}

	@objc private func checkForUpdates(_ sender: NSMenuItem) {
		// Apps updated before this check are no longer highlighted
		UpdateQueue.shared.clearRecentlyUpdatedApps()
		UpdateCheckCoordinator.shared.run()
	}

	@objc private func openSettings(_ sender: NSMenuItem) {
		(NSApp.delegate as? AppDelegate)?.showSettings()
	}


	// MARK: - Dock Icon

	/// Hides the Dock icon once the last window has been closed.
	private func windowDidClose() {
		guard isEnabled, NSApp.activationPolicy() == .regular else { return }

		let hasOpenWindows = NSApp.windows.contains { window in
			window.styleMask.contains(.titled) && !(window is NSPanel) && (window.isVisible || window.isMiniaturized)
		}

		if !hasOpenWindows {
			NSApp.setActivationPolicy(.accessory)
		}
	}

}

// MARK: - Menu Delegate

extension MenuBarController: NSMenuDelegate {

	func menuNeedsUpdate(_ menu: NSMenu) {
		rebuildMenu()
	}

	func menuWillOpen(_ menu: NSMenu) {
		isMenuOpen = true
	}

	func menuDidClose(_ menu: NSMenu) {
		isMenuOpen = false
	}

}
