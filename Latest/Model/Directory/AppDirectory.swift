//
//  DirectoryObserver.swift
//  Latest
//
//  Created by Max Langer on 02.01.18.
//  Copyright © 2018 Max Langer. All rights reserved.
//

import Cocoa
import CoreServices

/// Observes a directory containing applications.
///
/// Changes are observed recursively using FSEvents. This includes apps located in subfolders (like `/Applications/Utilities`) as well as apps that
/// are updated in place, where only the contents of the bundle change.
class AppDirectory {

	/// The url on which the listener reacts to changes on
	let url : URL

	/// The bundles collected within this directory.
	var bundles: [App.Bundle] {
		lock.withCriticalScope { _bundles }
	}

	typealias UpdateHandler = () -> Void

	/// The handler to be called once the directory contents change.
	let handler: UpdateHandler

	/// Storage for collected bundles.
	private var _bundles = [App.Bundle]()

	/// Whether the contents of the directory changed since bundles were last collected.
	private var _needsReload = false

	/// Lock guarding access to the bundles and reload state.
	private let lock = NSLock()

	/// The queue on which file system events are delivered.
	private let eventQueue = DispatchQueue(label: "AppDirectoryEventQueue")

	/// The file system event stream observing the directory.
	private var eventStream: FSEventStreamRef?

	/// The target handed to the event stream. Retained by the stream callback context, released after the stream is invalidated.
	private var eventStreamTarget: UnsafeMutableRawPointer?

	/// Initializes the directory and starts observing it.
	///
	/// The contents of the directory are collected immediately. The handler is called whenever the contents of the directory change afterwards.
	init(url: URL, updateHandler: @escaping UpdateHandler) {
		self.url = url
		self.handler = updateHandler

		reload()
		startObserving()
	}

	deinit {
		stopObserving()
	}


	// MARK: - Loading

	/// Collects all bundles in the directory from disk.
	func reload() {
		let bundles = BundleCollector.collectBundles(at: self.url)

		lock.withCriticalScope {
			_bundles = bundles
			_needsReload = false
		}
	}

	/// Collects all bundles if the directory changed since the last time bundles were collected.
	func reloadIfNeeded() {
		let needsReload = lock.withCriticalScope { _needsReload }
		if needsReload {
			reload()
		}
	}

	/// Called when the contents of the directory changed.
	fileprivate func contentsDidChange() {
		lock.withCriticalScope {
			_needsReload = true
		}

		handler()
	}


	// MARK: - Observation

	/// Weak reference to the directory, handed to the event stream callback.
	private final class EventStreamTarget {
		weak var directory: AppDirectory?

		init(directory: AppDirectory) {
			self.directory = directory
		}
	}

	/// Starts observing the directory recursively.
	private func startObserving() {
		let target = Unmanaged.passRetained(EventStreamTarget(directory: self)).toOpaque()

		var context = FSEventStreamContext(version: 0, info: target, retain: nil, release: nil, copyDescription: nil)
		let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
			guard let info else { return }
			let target = Unmanaged<EventStreamTarget>.fromOpaque(info).takeUnretainedValue()
			target.directory?.contentsDidChange()
		}

		// Coalesce events within a few seconds, updates usually cause a burst of changes.
		let latency: CFTimeInterval = 3
		guard let stream = FSEventStreamCreate(kCFAllocatorDefault, callback, &context, [url.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone)) else {
			Unmanaged<EventStreamTarget>.fromOpaque(target).release()
			return
		}

		FSEventStreamSetDispatchQueue(stream, eventQueue)
		FSEventStreamStart(stream)

		eventStream = stream
		eventStreamTarget = target
	}

	/// Stops observing the directory.
	private func stopObserving() {
		if let eventStream {
			FSEventStreamStop(eventStream)
			FSEventStreamInvalidate(eventStream)
			FSEventStreamRelease(eventStream)
		}

		// Release the target after any already scheduled callbacks have been performed.
		if let target = eventStreamTarget {
			eventQueue.async {
				Unmanaged<EventStreamTarget>.fromOpaque(target).release()
			}
		}

		eventStream = nil
		eventStreamTarget = nil
	}

}
