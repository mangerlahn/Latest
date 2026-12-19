//
//  ScheduledUpdateChecker.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import AppKit

/// Checks for updates periodically while the app is running.
///
/// Checks are scheduled using `NSBackgroundActivityScheduler`, which lets the system pick an energy efficient moment for each check. While automatic
/// checks are enabled, the app keeps running in the background after its main window has been closed.
final class ScheduledUpdateChecker: Observer {

	let id = UUID()

	/// The shared instance of the scheduled checker.
	static let shared = ScheduledUpdateChecker()

	/// The scheduler performing automatic checks, if enabled.
	private var scheduler: NSBackgroundActivityScheduler?

	/// The interval of the currently scheduled checks.
	private var scheduledInterval: TimeInterval?

	/// Observation of finished update checks.
	private var checkObservation: NSObjectProtocol?

	/// The date the current scheduling period started, either when checks were scheduled or when the last scheduled check ran.
	private var periodStartDate: Date?
	
	/// The approximate date of the next automatic check, if automatic checks are enabled.
	///
	/// The system picks the exact moment of each check, so it may happen a bit later.
	var nextCheckDate: Date? {
		guard let periodStartDate, let scheduledInterval else { return nil }
		return periodStartDate.addingTimeInterval(scheduledInterval)
	}

	/// Whether updates are checked automatically.
	var isEnabled: Bool {
		UpdateCheckSettings.shared.automaticallyChecksForUpdates
	}


	// MARK: - Scheduling

	/// Starts scheduling automatic checks based on the user's settings. Must be called on the main thread.
	func start() {
		dispatchPrecondition(condition: .onQueue(.main))

		UpdateCheckSettings.shared.add(self) { [weak self] in
			self?.settingsDidChange()
		}

		checkObservation = NotificationCenter.default.addObserver(forName: UpdateCheckCoordinator.didFinishCheckingNotification, object: nil, queue: .main) { [weak self] _ in
			self?.updateCheckDidFinish()
		}

		reschedule()

		if isEnabled && UpdateCheckSettings.shared.notifyAboutNewUpdates {
			UpdateNotifier.shared.requestAuthorization()
		}
	}

	/// Called when the user changed update check settings.
	private func settingsDidChange() {
		let wasEnabled = scheduledInterval != nil
		reschedule()

		// Ask for permission to post notifications once the user opts into automatic checks
		if isEnabled && (!wasEnabled || UpdateCheckSettings.shared.notifyAboutNewUpdates) && UpdateCheckSettings.shared.notifyAboutNewUpdates {
			UpdateNotifier.shared.requestAuthorization()
		}
	}

	/// Schedules automatic checks using the interval from the user's settings.
	private func reschedule() {
		let interval = UpdateCheckSettings.shared.checkInterval.timeInterval
		guard interval != scheduledInterval else { return }

		scheduler?.invalidate()
		scheduler = nil
		scheduledInterval = interval
		periodStartDate = nil

		guard let interval else { return }
		periodStartDate = Date()

		let scheduler = NSBackgroundActivityScheduler(identifier: (Bundle.main.bundleIdentifier ?? "Latest") + ".ScheduledUpdateCheck")
		scheduler.repeats = true
		scheduler.interval = interval
		scheduler.tolerance = interval / 10
		scheduler.qualityOfService = .utility

		scheduler.schedule { [weak self, weak scheduler] completion in
			if scheduler?.shouldDefer ?? false {
				completion(.deferred)
				return
			}

			DispatchQueue.main.async {
				guard let self else {
					completion(.finished)
					return
				}

				self.periodStartDate = Date()
				self.performCheck {
					completion(.finished)
				}
			}
		}

		self.scheduler = scheduler
	}

	/// Performs a single update check.
	private func performCheck(completion: @escaping () -> Void) {
		UpdateCheckCoordinator.shared.run(completion: completion)
	}


	// MARK: - Handling Results

	/// Called after any full update check finished.
	private func updateCheckDidFinish() {
		let updates = UpdateCheckCoordinator.shared.appProvider.displayedUpdates

		// The main window may be closed, keep the badge up to date.
		NSApplication.shared.dockTile.badgeLabel = updates.isEmpty ? nil : NumberFormatter.localizedString(from: updates.count as NSNumber, number: .none)

		// Only notify while the user is not looking at the app, and for checks the user opted into.
		let notify = isEnabled && UpdateCheckSettings.shared.notifyAboutNewUpdates && !NSApplication.shared.isActive
		UpdateNotifier.shared.process(availableUpdates: updates, notify: notify)
	}

}
