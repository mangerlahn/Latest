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
    }

    func applicationWillTerminate(_ aNotification: Notification) {
        // Insert code here to tear down your application
    }

	func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
		// Keep running in the background while updates are checked automatically. Otherwise, terminate once the main window is closed.
		return !ScheduledUpdateChecker.shared.isEnabled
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
