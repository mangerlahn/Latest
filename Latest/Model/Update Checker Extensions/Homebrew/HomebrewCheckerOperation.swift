//
//  HomebrewCheckerOperation.swift
//  Latest
//
//  Created by Max Langer on 12.03.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

import Cocoa

/// The operation for checking for updates via Homebrew.
class HomebrewCheckerOperation: StatefulOperation, UpdateCheckerOperation, @unchecked Sendable {
	
	static var sourceType: App.Source {
		return .none
	}
	
	/// The bundle to be checked for updates.
	private let bundle: App.Bundle
	
	/// The update fetched during the checking operation.
	fileprivate var update: App.Update?
	
	private let repository: UpdateRepository?
	
	static func canPerformUpdateCheck(forAppAt url: URL) -> Bool {
		return true
	}
		
	required init(with bundle: App.Bundle, repository: UpdateRepository?, completionBlock: @escaping UpdateCheckerCompletionBlock) {
		self.bundle =  bundle
		self.repository = repository
		
		super.init()
		
		self.completionBlock = {
			if let update = self.update {
				completionBlock(.success(update))
			} else {
				completionBlock(.failure(self.error ?? LatestError.updateInfoUnavailable))
			}
		}
	}
	
	
	// MARK: - Operation

	override func execute() {
		guard let repository else {
			self.finish()
			return
		}
		
		Self.lookUpUpdate(for: bundle, in: repository) { update in
			self.update = update
			self.finish()
		}
	}
	
	
	// MARK: - Update Information
	
	/// Looks up update information for the given bundle in the given repository.
	///
	/// Apps installed using Homebrew are updated by Homebrew. Other apps need to be opened to update them.
	static func lookUpUpdate(for bundle: App.Bundle, in repository: UpdateRepository, completion: @escaping (App.Update?) -> Void) {
		repository.updateInfo(for: bundle) { bundle, entry in
			guard let entry else {
				completion(nil)
				return
			}
			
			let action: App.Update.Action
			if let homebrew = Homebrew.installation(forUpdating: entry) {
				let token = entry.token
				action = .builtIn(block: { app in
					UpdateQueue.shared.addOperation(HomebrewUpdateOperation(caskToken: token, homebrew: homebrew, bundleIdentifier: app.bundleIdentifier, appIdentifier: app.identifier))
				})
			} else {
				action = .external(label: bundle.name, block: { app in
					app.open()
				})
			}
			
			completion(App.Update(app: bundle, remoteVersion: entry.version, minimumOSVersion: entry.minimumOSVersion, source: .homebrew, date: nil, releaseNotes: nil, updateAction: action))
		}
	}
	
}
