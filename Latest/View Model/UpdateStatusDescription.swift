//
//  UpdateStatusDescription.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Foundation

/// Describes the state of update checks and ongoing updates, shared by the main window and the menu bar extra.
enum UpdateStatusDescription {

	/// Apps with updates available, as they are presented to the user.
	static var displayedUpdates: [App] {
		UpdateCheckCoordinator.shared.appProvider.displayedUpdates
	}

	/// A summary of available updates and ongoing activity, like "3 Updates Available · checked 5 minutes ago".
	///
	/// While apps are being updated or updates are being checked, the summary describes that activity instead. When `includesLastCheck` is false, the
	/// summary leaves out when updates were checked.
	static func summary(forNumberOfUpdates count: Int, includesLastCheck: Bool = true) -> String {
		let numberOfUpdatingApps = UpdateQueue.shared.numberOfUpdatingApps
		if numberOfUpdatingApps > 0 {
			let format = NSLocalizedString("NumberOfAppsUpdating", comment: "Window subtitle while apps are being updated. The placeholder is filled with the number of apps.")
			return String.localizedStringWithFormat(format, numberOfUpdatingApps)
		}

		if UpdateCheckCoordinator.shared.isCheckingForUpdates {
			return NSLocalizedString("CheckingForUpdatesStatus", comment: "Window subtitle while updates are being checked.")
		}

		let format = NSLocalizedString("NumberOfUpdatesAvailable", comment: "number of updates available")
		var components = [String.localizedStringWithFormat(format, count)]

		if includesLastCheck, let lastCheckDate = UpdateCheckCoordinator.shared.lastCheckDate {
			let lastCheckFormat = NSLocalizedString("LastCheckDescription", comment: "Part of the window subtitle describing when updates were checked last. The placeholder is filled with a relative date, like '3 minutes ago'.")
			components.append(String(format: lastCheckFormat, relativeDescription(for: lastCheckDate)))
		}

		return components.joined(separator: " · ")
	}

	/// Returns a description of the given date relative to now, like "3 minutes ago".
	static func relativeDescription(for date: Date) -> String {
		// Avoid describing very recent dates as "in 0 seconds"
		if abs(date.timeIntervalSinceNow) < 60 {
			return NSLocalizedString("JustNowDescription", comment: "Relative description of a date less than a minute ago or from now.")
		}

		let formatter = RelativeDateTimeFormatter()
		formatter.unitsStyle = .full
		return formatter.localizedString(for: date, relativeTo: Date())
	}

	/// A short description of the update of the given app, like "2.7.3 → 2.8".
	///
	/// While the app is being updated, the current step of the update is described instead, like "Downloading".
	static func updateDescription(for app: App) -> String? {
		if app.isUpdating, let title = UpdateQueue.shared.state(for: app.identifier).localizedTitle {
			return title
		}

		guard let versionInformation = app.localizedVersionInformation else { return nil }
		guard app.updateAvailable, let newVersion = versionInformation.newVersion else {
			return versionInformation.currentVersion
		}

		return String(format: NSLocalizedString("VersionTransitionFormat", comment: "Short description of an available update, showing the installed and the new version, e.g. '2.7.3 → 2.8'. The first placeholder is the installed version, the second one the new version."), versionInformation.currentVersion, newVersion)
	}

}
