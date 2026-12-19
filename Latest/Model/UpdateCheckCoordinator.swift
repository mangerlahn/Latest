//
//  UpdateCheckCoordinator.swift
//  Latest
//
//  Created by Max Langer on 07.04.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Foundation

/**
 Protocol that defines some methods on reporting the progress of the update checking process.
 */
protocol UpdateCheckProgressReporting : AnyObject {
    
	/// Indicates that the scan process has been started.
	func updateCheckerDidStartScanningForApps(_ updateChecker: UpdateCheckCoordinator)

	/**
	The process of checking apps for updates has started
	- parameter numberOfApps: The number of apps that will be checked
	*/
	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didStartCheckingApps numberOfApps: Int)

	/// Indicates that a single app has been checked.
	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didCheckApp: App)

	/// Called after the update checker finished checking for updates.
	func updateCheckerDidFinishCheckingForUpdates(_ updateChecker: UpdateCheckCoordinator)
	
}

/**
 UpdateCheckCoordinator handles the logic for checking for updates.
 Each new method of checking for updates should be implemented in its own extension and then included in the `updateMethods` array
 */
class UpdateCheckCoordinator {
    
    typealias UpdateCheckerCallback = (_ app: App.Bundle) -> Void
	
	/// Posted on the main thread after a full update check started.
	static let didStartCheckingNotification = Notification.Name("UpdateCheckCoordinatorDidStartChecking")
	
	/// Posted on the main thread after a full update check finished.
	static let didFinishCheckingNotification = Notification.Name("UpdateCheckCoordinatorDidFinishChecking")
	
	/// The object holding the apps found by the checker.
	var appProvider: AppProviding {
		return self.dataStore
	}
        
	
	// MARK: - Initialization
	
	/// The shared instance of the update checker.
	static let shared = UpdateCheckCoordinator()
	
	init() {
		// Refresh apps once they have been updated from within Latest
		NotificationCenter.default.addObserver(forName: UpdateOperation.didFinishUpdateNotification, object: nil, queue: .main) { [weak self] notification in
			self?.updateOperationDidFinish(notification)
		}
	}
	
	
	// MARK: - Update Checking
	
	/// The loading states of the app library.
	private enum LibraryState {
		/// Apps have not been loaded yet.
		case notLoaded
		
		/// Apps are currently loaded for the first time.
		case loading
		
		/// Apps have been loaded at least once.
		case loaded
	}
	
	/// The loading state of the app library. Only accessed on the main thread.
	private var libraryState = LibraryState.notLoaded
	
	/// Whether a full update check is currently running. Only accessed on the main thread.
	private(set) var isCheckingForUpdates = false
	
	/// The date the last full update check finished, if any.
	private(set) var lastCheckDate: Date?
	
	/// Handlers to be called once the current full update check finishes. Only accessed on the main thread.
	private var completionHandlers = [() -> Void]()

	/// The delegate for the progress of the entire update checking progress
    weak var progressDelegate : UpdateCheckProgressReporting?
	
	/// The library containing all bundles loaded from disk.
	private lazy var library: AppLibrary = {
		return AppLibrary { [weak self] bundles in
			self?.libraryDidChange(bundles)
		}
	}()
	
	/// The data store updated apps should be passed to
	private let dataStore = AppDataStore()
	
	/// The queue to run update checks on.
	private let updateOperationQueue: OperationQueue = {
		let operationQueue = OperationQueue()
		
		// Allow 10 simultaneous updates
		operationQueue.maxConcurrentOperationCount = 10
		
		return operationQueue
	}()
	
	/// Initiate the update check, if not already running.
	///
	/// All app directories are read from disk again before checking for updates, so that changes missed by directory observation are picked up.
	/// The optional completion handler is called on the main thread once the check finished. Must be called on the main thread.
	func run(completion: (() -> Void)? = nil) {
		dispatchPrecondition(condition: .onQueue(.main))
		
		if let completion {
			self.completionHandlers.append(completion)
		}
		
		self.progressDelegate?.updateCheckerDidStartScanningForApps(self)
		
		// Only run one check at a time
		guard !self.isCheckingForUpdates else { return }
		self.isCheckingForUpdates = true
		NotificationCenter.default.post(name: Self.didStartCheckingNotification, object: self)

		switch self.libraryState {
		case .notLoaded:
			// The initial check is performed once the library finished loading
			self.libraryState = .loading
			self.library.startQuery()
			
		case .loading:
			// The initial check is already scheduled
			()
			
		case .loaded:
			self.library.reload { bundles in
				_ = self.dataStore.set(appBundles: Set(bundles))
				self.runUpdateCheck(on: bundles, isFullCheck: true)
			}
		}
	}
	
	/// Called whenever the library loaded new contents.
	private func libraryDidChange(_ bundles: [App.Bundle]) {
		// Set new bundles and check apps that are new or changed
		let newApps = self.dataStore.set(appBundles: Set(bundles))
		
		DispatchQueue.main.async {
			if self.libraryState == .loading {
				// Initial load, perform a full check
				self.libraryState = .loaded
				self.runUpdateCheck(on: bundles, isFullCheck: true)
			} else {
				self.runUpdateCheck(on: newApps.map({ $0.bundle }), isFullCheck: false)
			}
		}
	}
	
	/// Performs the update check on the given bundles.
	///
	/// Full checks report their progress to the progress delegate and call completion handlers once finished. Partial checks are performed silently.
	private func runUpdateCheck(on bundles: [App.Bundle], isFullCheck: Bool) {
		// Nothing to do
		guard isFullCheck || !bundles.isEmpty else { return }
		
		let repository = UpdateRepository.newRepository()
		let operations = bundles.compactMap { bundle in
			return Self.operation(forChecking: bundle, repository: repository) { result in
				self.didCheck(bundle, result, reportProgress: isFullCheck)
			}
		}
		
		DispatchQueue.global().async {
			self.performUpdateCheck(with: operations, isFullCheck: isFullCheck)
		}
	}
	
	/// Performs update checks for the given check operations.
	private func performUpdateCheck(with operations: [UpdateCheckerOperation], isFullCheck: Bool) {
		assert(!Thread.current.isMainThread, "Must not be called on main thread.")
		
		// Inform delegate of update check
		if isFullCheck {
			DispatchQueue.main.async {
				self.progressDelegate?.updateChecker(self, didStartCheckingApps: operations.count)
			}
		}
		
		// Start update check
		self.updateOperationQueue.addOperations(operations, waitUntilFinished: true)
		
		if isFullCheck {
			DispatchQueue.main.async {
				self.didFinishFullCheck()
			}
		}
	}
	
	/// Finalizes a full update check.
	private func didFinishFullCheck() {
		self.isCheckingForUpdates = false
		self.lastCheckDate = Date()
		
		// Update Checks finished
		self.progressDelegate?.updateCheckerDidFinishCheckingForUpdates(self)
		NotificationCenter.default.post(name: Self.didFinishCheckingNotification, object: self)
		
		let completionHandlers = self.completionHandlers
		self.completionHandlers = []
		completionHandlers.forEach { $0() }
	}
    
	/// Callback to notify that an app has been updated.
	private func didCheck(_ bundle: App.Bundle, _ update: Result<App.Update, Error>?, reportProgress: Bool) {
		guard let app = self.dataStore.set(update, for: bundle), reportProgress else { return }
		
		DispatchQueue.main.async {
			self.progressDelegate?.updateChecker(self, didCheckApp: app)
		}
    }
	
	
	// MARK: - Refreshing Updated Apps
	
	/// Delays after which an updated app is read from disk again.
	///
	/// Some updaters (like the Mac App Store) finish installing an app a bit after the update operation reported completion. Reading the app
	/// multiple times makes sure that the new version is picked up.
	private static let refreshDelays: [TimeInterval] = [2, 10, 30]
	
	/// Called after an app has been updated from within Latest.
	private func updateOperationDidFinish(_ notification: Notification) {
		guard let identifier = notification.userInfo?[UpdateOperation.appIdentifierUserInfoKey] as? App.Bundle.Identifier else { return }
		
		// Without a loaded library, there is nothing to refresh
		guard self.libraryState == .loaded else { return }
		
		let previousVersion = self.dataStore.app(with: identifier)?.version
		self.refreshLibrary(afterUpdateOf: identifier, previousVersion: previousVersion, delays: Self.refreshDelays[...])
	}
	
	/// Reads apps from disk after the given delay and checks changed apps for updates.
	///
	/// This is done until the version of the updated app changed, or all delays have been used.
	private func refreshLibrary(afterUpdateOf identifier: App.Bundle.Identifier, previousVersion: Version?, delays: ArraySlice<TimeInterval>) {
		guard let delay = delays.first else { return }
		
		DispatchQueue.global().asyncAfter(deadline: .now() + delay) {
			self.library.reload { bundles in
				// Updated apps are re-evaluated immediately, changed apps are checked again
				let newApps = self.dataStore.set(appBundles: Set(bundles))
				self.runUpdateCheck(on: newApps.map({ $0.bundle }), isFullCheck: false)
				
				// Try again later if the app did not change yet
				if let previousVersion, let version = self.dataStore.app(with: identifier)?.version, version == previousVersion {
					self.refreshLibrary(afterUpdateOf: identifier, previousVersion: previousVersion, delays: delays.dropFirst())
				}
			}
		}
	}
	
}

// MARK: - Update Checking Operations

extension UpdateCheckCoordinator {
	
	/// List of available update checking operations.
	private static var availableOperations: [UpdateCheckerOperation.Type] {
		return [
			MacAppStoreUpdateCheckerOperation.self,
			SparkleUpdateCheckerOperation.self,
			ElectronCheckerOperation.self,
			HomebrewCheckerOperation.self
		]
	}
	
	/// Returns the update source for the app at the given url.
	static func source(forAppAt url: URL) -> App.Source? {
		return self.availableOperations.first { $0.canPerformUpdateCheck(forAppAt: url) }?.sourceType
	}
	
	/// Returns the update check operation for the given app bundle.
	static func operation(forChecking bundle: App.Bundle, repository: UpdateRepository?, completion: @escaping UpdateCheckerOperation.UpdateCheckerCompletionBlock) -> UpdateCheckerOperation? {
		return self.availableOperations.first { $0.sourceType == bundle.source }?.init(with: bundle, repository: repository, completionBlock: completion)
	}
	
}
