//
//  AppDelegate.swift
//  Latest
//
//  Created by Max Langer on 15.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Cocoa
import UserNotifications

@main
class AppDelegate: NSObject, NSApplicationDelegate {

	/// The controller of the main window, if it had to be recreated after being closed.
	private var mainWindowController: NSWindowController?

    func applicationDidFinishLaunching(_ aNotification: Notification) {
		UpdateNotifier.shared.configure(with: self)
		ScheduledUpdateChecker.shared.start()
		MenuBarController.shared.start()

		// When opened at login, stay in the menu bar instead of showing the main window
		if MenuBarController.shared.isEnabled && Self.isLaunchedAsLoginItem {
			NSApplication.shared.windows.first(where: { $0.identifier?.rawValue == "MainWindow" })?.close()
		}
    }

    func applicationWillTerminate(_ aNotification: Notification) {
        // Insert code here to tear down your application
    }

	func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
		// Keep running in the background while updates are checked automatically, or in the menu bar. Otherwise, terminate once the main window is closed.
		return !ScheduledUpdateChecker.shared.isEnabled && !MenuBarController.shared.isEnabled
	}

	func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
		if !flag {
			showMainWindow()
		}

		return true
	}


	// MARK: - Main Window

	/// Brings the main window to the front, recreating it if needed.
	func showMainWindow() {
		showDockIcon()

		if let window = NSApplication.shared.windows.first(where: { $0.identifier?.rawValue == "MainWindow" }) {
			window.makeKeyAndOrderFront(nil)
		} else if let controller = NSStoryboard.main?.instantiateInitialController() as? NSWindowController {
			mainWindowController = controller
			controller.showWindow(nil)
		}

		if #available(macOS 14.0, *) {
			NSApplication.shared.activate()
		} else {
			NSApplication.shared.activate(ignoringOtherApps: true)
		}
	}

	/// Brings the main window to the front and selects the given app in it.
	func showMainWindow(selecting app: App) {
		showMainWindow()

		let windowController = NSApplication.shared.windows.lazy.compactMap({ $0.windowController as? MainWindowController }).first
		windowController?.listViewController.select(app)
	}

	/// Opens the settings window.
	func showSettings() {
		showDockIcon()

		// The settings window is shown by the Settings item of the app menu
		if let appMenu = NSApplication.shared.mainMenu?.item(at: 0)?.submenu, let index = appMenu.items.firstIndex(where: { $0.keyEquivalent == "," }) {
			appMenu.performActionForItem(at: index)
		}

		if #available(macOS 14.0, *) {
			NSApplication.shared.activate()
		} else {
			NSApplication.shared.activate(ignoringOtherApps: true)
		}
	}

	/// Shows the Dock icon, which is hidden while Latest only runs in the menu bar.
	private func showDockIcon() {
		if NSApplication.shared.activationPolicy() != .regular {
			NSApplication.shared.setActivationPolicy(.regular)
		}
	}

	/// Whether the app was opened automatically when the user logged in.
	private static var isLaunchedAsLoginItem: Bool {
		guard let event = NSAppleEventManager.shared().currentAppleEvent, event.eventID == AEEventID(kAEOpenApplication) else { return false }
		return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
	}

}

// MARK: - Notifications

extension AppDelegate: UNUserNotificationCenterDelegate {

	func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
		let actionIdentifier = response.actionIdentifier

		DispatchQueue.main.async {
			if actionIdentifier == UpdateNotifier.updateAllActionIdentifier {
				UpdateCheckCoordinator.shared.appProvider.updateAll()
			}

			self.showMainWindow()
			completionHandler()
		}
	}

	func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
		completionHandler([.banner, .list])
	}

}
