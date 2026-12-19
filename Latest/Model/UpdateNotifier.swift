//
//  UpdateNotifier.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Foundation
import UserNotifications

/// Posts user notifications about newly found updates.
///
/// The user is notified about every update only once. Updates the user has already been notified about, or which were found while the app was in
/// use, do not cause another notification.
final class UpdateNotifier {

	/// The shared instance of the notifier.
	static let shared = UpdateNotifier()

	/// The category of notifications about available updates.
	static let categoryIdentifier = "AvailableUpdates"

	/// The identifier of the notification action updating all apps.
	static let updateAllActionIdentifier = "UpdateAll"

	/// User defaults key storing updates that are already known to the user.
	private static let knownUpdatesKey = "KnownUpdatesKey"

	/// The identifier of the posted notification. Using a fixed identifier replaces older notifications.
	private static let notificationIdentifier = "AvailableUpdatesNotification"

	/// The notification center used for posting notifications.
	private var center: UNUserNotificationCenter {
		UNUserNotificationCenter.current()
	}


	// MARK: - Setup

	/// Sets up notification handling with the given delegate.
	func configure(with delegate: UNUserNotificationCenterDelegate) {
		center.delegate = delegate

		let updateAllAction = UNNotificationAction(identifier: Self.updateAllActionIdentifier, title: NSLocalizedString("UpdateAllAction", comment: "Action to update all apps that can be updated from within Latest."), options: [])
		let category = UNNotificationCategory(identifier: Self.categoryIdentifier, actions: [updateAllAction], intentIdentifiers: [], options: [])
		center.setNotificationCategories([category])
	}

	/// Asks the user for permission to post notifications, if not already determined.
	func requestAuthorization() {
		center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
	}


	// MARK: - Notifying

	/// Processes the given list of available updates.
	///
	/// If `notify` is true, a notification is posted for any update that was not known before. The given updates are remembered as known updates.
	func process(availableUpdates apps: [App], notify: Bool) {
		let updates = Dictionary(apps.map { (Self.key(for: $0), $0) }, uniquingKeysWith: { first, _ in first })

		let knownUpdates = Set(UserDefaults.standard.stringArray(forKey: Self.knownUpdatesKey) ?? [])
		UserDefaults.standard.set(Array(updates.keys), forKey: Self.knownUpdatesKey)

		let newUpdates = updates.filter { !knownUpdates.contains($0.key) }.map { $0.value }
		guard notify, !newUpdates.isEmpty else { return }

		postNotification(about: newUpdates, allUpdates: apps)
	}

	/// Posts a notification about the given new updates.
	private func postNotification(about newUpdates: [App], allUpdates: [App]) {
		let content = UNMutableNotificationContent()

		let format = NSLocalizedString("NumberOfUpdatesAvailable", comment: "number of updates available")
		content.title = String.localizedStringWithFormat(format, allUpdates.count)
		content.body = Self.summary(of: newUpdates.map { $0.name })
		content.threadIdentifier = Self.categoryIdentifier

		// Offer updating all apps right away, if possible
		if allUpdates.contains(where: { $0.usesBuiltInUpdater }) {
			content.categoryIdentifier = Self.categoryIdentifier
		}

		let request = UNNotificationRequest(identifier: Self.notificationIdentifier, content: content, trigger: nil)

		center.getNotificationSettings { settings in
			switch settings.authorizationStatus {
			case .authorized, .provisional:
				self.center.add(request)
			default:
				()
			}
		}
	}


	// MARK: - Utilities

	/// Returns a key uniquely identifying the update of the given app.
	private static func key(for app: App) -> String {
		let version = app.remoteVersion.map { "\($0.versionNumber ?? "")-\($0.buildNumber ?? "")" } ?? ""
		return "\(app.fileURL.path)@\(version)"
	}

	/// Returns a short, localized summary listing the given app names.
	///
	/// At most three apps are listed by name, for example "Safari, Xcode, Pages and 2 other apps".
	static func summary(of names: [String]) -> String {
		let sortedNames = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
		let maximumNumberOfNames = 3

		var items = Array(sortedNames.prefix(maximumNumberOfNames))
		if sortedNames.count > maximumNumberOfNames {
			let format = NSLocalizedString("NumberOfOtherApps", comment: "Summary of apps that are not listed by name, used at the end of a list of app names. Example: 'Safari, Xcode, Pages and 2 other apps'")
			items.append(String.localizedStringWithFormat(format, sortedNames.count - maximumNumberOfNames))
		}

		return ListFormatter.localizedString(byJoining: items)
	}

}
