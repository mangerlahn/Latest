//
//  AppLibrary.swift
//  Latest
//
//  Created by Max Langer on 08.01.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

import Foundation

/// Observes the local collection of apps and notifies its owner of changes.
class AppLibrary {

	/// The handler to be called when apps change locally.
	typealias UpdateHandler = ([App.Bundle]) -> Void
	let updateHandler: UpdateHandler

	/// A list of all application bundles that are available locally.
	var bundles: [App.Bundle] {
		currentDirectories.flatMap { $0.bundles }
	}

	/// The observed directories, mapped by their URL.
	private var directories = [URL: AppDirectory]()

	/// Lock guarding access to the directories.
	private let directoriesLock = NSLock()

	/// Thread-safe snapshot of the observed directories.
	private var currentDirectories: [AppDirectory] {
		directoriesLock.withCriticalScope { Array(directories.values) }
	}

	/// Schedules updates after directory contents changed.
	private let updateScheduler = DispatchSource.makeUserDataAddSource(queue: .global())

	/// Initializes the library with the given handler for updates.
	init(handler: @escaping UpdateHandler) {
		self.updateHandler = handler

		updateScheduler.setEventHandler() { [weak self] in
			guard let self else { return }

			// Multiple content changes can occur in a short time (for example while an app is being updated), coalesce further updates.
			Thread.sleep(forTimeInterval: 10)

			self.currentDirectories.forEach { $0.reloadIfNeeded() }
			self.performUpdate()
		}

		updateScheduler.activate()
	}


	// MARK: - Actions

	/// Starts observing app directories. The update handler is called once all directories have been loaded initially.
	func startQuery() {
		DispatchQueue.global().async {
			self.setupDirectoryObservers()
		}
	}

	/// Reads all observed directories from disk again and returns the found bundles.
	///
	/// Directory observation may miss changes, for example if an app is updated in place. This method makes sure that the returned bundles
	/// reflect the current state on disk. The completion handler is called on a background queue.
	func reload(completion: @escaping ([App.Bundle]) -> Void) {
		DispatchQueue.global().async {
			self.currentDirectories.forEach { $0.reload() }
			completion(self.bundles)
		}
	}

	private func setupDirectoryObservers() {
		let urls = directoryStore.URLs.filter { directoryStore.isReachable($0) }
		let existingDirectories = directoriesLock.withCriticalScope { directories }

		// Reuse existing directory observations if possible. New directories collect their contents immediately.
		let newDirectories = Dictionary(urls.map { url in
			return (url, existingDirectories[url] ?? AppDirectory(url: url) { [weak self] in
				// Schedule update
				self?.updateScheduler.add(data: 1)
			})
		}, uniquingKeysWith: { first, _ in first })

		directoriesLock.withCriticalScope {
			directories = newDirectories
		}

		// Call update immediately. Using the scheduler delays the update.
		self.performUpdate()
	}

	private func performUpdate() {
		updateHandler(bundles)
	}



	// MARK: - Directory Handling

	/// The store handling application directories.
	private lazy var directoryStore = {
		AppDirectoryStore(updateHandler: self.startQuery)
	}()

}
