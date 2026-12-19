//
//  Settings.swift
//  Latest
//
//  Created by Max Langer on 08.12.23.
//  Copyright © 2023 Max Langer. All rights reserved.
//

import Foundation

/// Observable front end to update checking preferences.
struct UpdateCheckSettings: Observable {

	/// Intervals in which updates can be checked automatically.
	enum CheckInterval: Int, CaseIterable {
		/// Updates are only checked when the user requests it, or the main window opens.
		case never = 0

		/// Updates are checked every hour.
		case hourly

		/// Updates are checked once a day.
		case daily

		/// Updates are checked once a week.
		case weekly

		/// The duration between two checks, `nil` if updates should not be checked automatically.
		var timeInterval: TimeInterval? {
			switch self {
			case .never: nil
			case .hourly: 60 * 60
			case .daily: 24 * 60 * 60
			case .weekly: 7 * 24 * 60 * 60
			}
		}

		/// A user-displayable name of the interval.
		var displayName: String {
			switch self {
			case .never: NSLocalizedString("NeverCheckInterval", comment: "Option to never check for updates automatically. Displayed in settings with title: 'Check for updates:' -> 'Manually'")
			case .hourly: NSLocalizedString("HourlyCheckInterval", comment: "Option to check for updates every hour. Displayed in settings with title: 'Check for updates:' -> 'Every Hour'")
			case .daily: NSLocalizedString("DailyCheckInterval", comment: "Option to check for updates once a day. Displayed in settings with title: 'Check for updates:' -> 'Every Day'")
			case .weekly: NSLocalizedString("WeeklyCheckInterval", comment: "Option to check for updates once a week. Displayed in settings with title: 'Check for updates:' -> 'Every Week'")
			}
		}
	}

	private enum Key: String {
		case checkInterval = "AutomaticUpdateCheckIntervalKey"
		case notifyAboutNewUpdates = "NotifyAboutNewUpdatesKey"
		case updateAppsUsingHomebrew = "UpdateAppsUsingHomebrewKey"
		case showsMenuBarExtra = "ShowsMenuBarExtraKey"
	}

	var observers = [UUID : ObservationHandler]()

	private init() {
		// Default settings. Automatic checks are opt-in, as they keep the app running in the background.
		UserDefaults.standard.register(defaults: [
			Key.checkInterval.rawValue: CheckInterval.never.rawValue,
			Key.notifyAboutNewUpdates.rawValue: true,
			Key.updateAppsUsingHomebrew.rawValue: true,
			Key.showsMenuBarExtra.rawValue: false
		])
	}

	static var shared: UpdateCheckSettings = {
		return UpdateCheckSettings()
	}()


	// MARK: - Accessors

	/// The interval in which updates are checked automatically.
	var checkInterval: CheckInterval {
		get {
			CheckInterval(rawValue: UserDefaults.standard.integer(forKey: Key.checkInterval.rawValue)) ?? .never
		}
		set {
			set(newValue.rawValue, for: .checkInterval)
		}
	}

	/// Whether updates are checked automatically.
	var automaticallyChecksForUpdates: Bool {
		checkInterval.timeInterval != nil
	}

	/// Whether a notification should be shown when automatic checks find new updates.
	var notifyAboutNewUpdates: Bool {
		get {
			UserDefaults.standard.bool(forKey: Key.notifyAboutNewUpdates.rawValue)
		}
		set {
			set(newValue, for: .notifyAboutNewUpdates)
		}
	}
	
	/// Whether apps installed with Homebrew are updated by running Homebrew.
	var updatesAppsUsingHomebrew: Bool {
		get {
			UserDefaults.standard.bool(forKey: Key.updateAppsUsingHomebrew.rawValue)
		}
		set {
			set(newValue, for: .updateAppsUsingHomebrew)
		}
	}

	
	/// Whether Latest shows its menu bar extra, and keeps running without a Dock icon once its windows are closed.
	var showsMenuBarExtra: Bool {
		get {
			UserDefaults.standard.bool(forKey: Key.showsMenuBarExtra.rawValue)
		}
		set {
			set(newValue, for: .showsMenuBarExtra)
		}
	}


	// MARK: - Utilities

	private func set(_ value: Any, for key: Key) {
		UserDefaults.standard.set(value, forKey: key.rawValue)

		DispatchQueue.main.async {
			self.notify()
		}
	}

}
