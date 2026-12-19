//
//  UpdateQueue.swift
//  Latest
//
//  Created by Max Langer on 01.07.19.
//  Copyright © 2019 Max Langer. All rights reserved.
//

import Foundation

/// The queue where update operations are scheduled on.
class UpdateQueue: OperationQueue, @unchecked Sendable {
	
	// MARK: - Initialization
	private override init() {
		super.init()
		
		self.maxConcurrentOperationCount = 3
		
		// Remember apps that have been updated successfully
		NotificationCenter.default.addObserver(forName: UpdateOperation.didFinishUpdateNotification, object: nil, queue: .main) { [weak self] notification in
			guard let identifier = notification.userInfo?[UpdateOperation.appIdentifierUserInfoKey] as? App.Bundle.Identifier else { return }
			self?.markAsRecentlyUpdated(identifier)
		}
	}
	
	/// The shared instance of the queue.
	static let shared = UpdateQueue()
	
	
	// MARK: - Public Methods
	
	/// The handler forwarding the current progress state.
	typealias ProgressHandler = (_: App.Bundle.Identifier) -> Void
	
	/// Cancels the update operation for the given app.
	func cancelUpdate(for identifier: App.Bundle.Identifier) {
		guard let operation = self.operation(for: identifier) else { return }
		operation.cancel()
	}
	
	/// Whether the queue contains an update operation for the given app.
	func contains(_ identifier: App.Bundle.Identifier) -> Bool {
		return self.operation(for: identifier) != nil
	}
	
	/// Returns the state for a given app.
	///
	/// The error of a failed update is reported until the app is updated again.
	func state(for identifier: App.Bundle.Identifier) -> UpdateOperation.ProgressState {
		if let state = self.operation(for: identifier)?.progressState {
			return state
		}
		
		if let error = self.failure(for: identifier) {
			return .error(error)
		}
		
		return .none
	}
	
	/// The number of apps that are currently being updated.
	var numberOfUpdatingApps: Int {
		return self.operations.filter { !$0.isFinished }.count
	}
	
	override func addOperation(_ op: Operation) {
		// Abort if the operation is of an unknown type
		guard let operation = op as? UpdateOperation else {
			assertionFailure("Added unknown operation \(op.self) to update queue.")
			return
		}
		
		// Abort if the app is already in the queue
		if !self.contains(operation.appIdentifier) {
			self.clearHistory(for: operation.appIdentifier)
			super.addOperation(op)
			
			operation.progressHandler = { identifier in
				self.notifyObservers(for: identifier)
			}
		}
	}
	
	
	// MARK: - Observer Handling
	
	/// The handler for notifying observers about changes to the update state.
	typealias ObserverHandler = (_: UpdateOperation.ProgressState) -> Void

	/// A mapping of observers associated with apps.
	private var observers = [App.Bundle.Identifier : [NSObject: ObserverHandler]]()
	
	/// Adds the observer if it is not already registered.
	func addObserver(_ observer: NSObject, to identifier: App.Bundle.Identifier, handler: @escaping ObserverHandler) {
		var observers = self.observers[identifier] ?? [:]
		
		// Only add the observer, if it is not already installed.
		guard observers[observer] == nil else {
			return
		}
		
		observers[observer] = handler
		
		// Call handler immediately to propagate initial state
		handler(self.state(for: identifier))
		
		// Update observers
		self.observers[identifier] = observers
	}
	
	/// Removes the observer.
	func removeObserver(_ observer: NSObject, for identifier: App.Bundle.Identifier) {
		self.observers[identifier]?.removeValue(forKey: observer)
	}
		
	/// Posted on the main thread whenever the update state of any app changes.
	static let didChangeNotification = Notification.Name("UpdateQueueDidChange")
	
	/// Notifies observers about state changes.
	private func notifyObservers(for identifier: App.Bundle.Identifier) {
		let state = self.state(for: identifier)
		
		// Remember failed updates, unless the user cancelled them
		if case .error(let error) = state, !(self.operation(for: identifier)?.isCancelled ?? false) {
			self.recordFailure(error, for: identifier)
		}
		
		DispatchQueue.main.async {
			self.observers[identifier]?.forEach { (key: NSObject, handler: UpdateQueue.ObserverHandler) in
				handler(state)
			}
			
			NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
		}
	}
	
	
	// MARK: - Update History
	
	/// Protects the update history, which is accessed from multiple threads.
	private let historyLock = NSLock()
	
	/// Errors of failed updates, by app.
	private var failures = [App.Bundle.Identifier: Error]()
	
	/// Apps that have been updated successfully since the history was last cleared.
	private var recentlyUpdatedIdentifiers = Set<App.Bundle.Identifier>()
	
	/// Returns the error of the last update of the given app, if it failed.
	func failure(for identifier: App.Bundle.Identifier) -> Error? {
		historyLock.lock()
		defer { historyLock.unlock() }
		
		return failures[identifier]
	}
	
	/// Whether the given app has been updated successfully since the history was last cleared.
	func wasRecentlyUpdated(_ identifier: App.Bundle.Identifier) -> Bool {
		historyLock.lock()
		defer { historyLock.unlock() }
		
		return recentlyUpdatedIdentifiers.contains(identifier)
	}
	
	/// Records that updating the given app failed.
	func recordFailure(_ error: Error, for identifier: App.Bundle.Identifier) {
		historyLock.lock()
		failures[identifier] = error
		historyLock.unlock()
	}
	
	/// Records that the given app has been updated successfully.
	func markAsRecentlyUpdated(_ identifier: App.Bundle.Identifier) {
		historyLock.lock()
		recentlyUpdatedIdentifiers.insert(identifier)
		failures.removeValue(forKey: identifier)
		historyLock.unlock()
		
		self.postChangeNotification()
	}
	
	/// Forgets which apps have been updated recently. Failed updates are kept, until the app is updated again.
	func clearRecentlyUpdatedApps() {
		historyLock.lock()
		let hadRecentUpdates = !recentlyUpdatedIdentifiers.isEmpty
		recentlyUpdatedIdentifiers.removeAll()
		historyLock.unlock()
		
		if hadRecentUpdates {
			self.postChangeNotification()
		}
	}
	
	/// Removes all history of the given app, as it is about to be updated again.
	private func clearHistory(for identifier: App.Bundle.Identifier) {
		historyLock.lock()
		failures.removeValue(forKey: identifier)
		recentlyUpdatedIdentifiers.remove(identifier)
		historyLock.unlock()
	}
	
	/// Posts the change notification on the main thread.
	private func postChangeNotification() {
		DispatchQueue.main.async {
			NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
		}
	}
	
	
	// MARK: - Helper
	
	/// Returns the operation for the given app.
	private func operation(for identifier: App.Bundle.Identifier) -> UpdateOperation? {
		guard let updateOperations = self.operations as? [UpdateOperation] else {
			fatalError("Unknown operations in update queue")
		}
				
		return updateOperations.first(where: { $0.appIdentifier == identifier })
	}
		
}
