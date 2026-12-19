//
//  ElectronCheckerOperation.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Foundation

/// The operation for checking for updates of Electron apps that use the auto updater of electron-builder.
///
/// Update information is read from the update feed of the app. Apps installed using Homebrew are updated by Homebrew instead. If the feed can't be read,
/// version information provided by Homebrew is used.
class ElectronCheckerOperation: StatefulOperation, UpdateCheckerOperation, @unchecked Sendable {
	
	static var sourceType: App.Source {
		return .electron
	}
	
	static func canPerformUpdateCheck(forAppAt url: URL) -> Bool {
		return configuration(forAppAt: url) != nil
	}
	
	/// Returns the update configuration of the app at the given URL, if available.
	private static func configuration(forAppAt url: URL) -> ElectronUpdateFeed.Configuration? {
		guard let contents = try? String(contentsOf: ElectronUpdateFeed.configurationURL(forAppAt: url), encoding: .utf8) else {
			return nil
		}
		
		return ElectronUpdateFeed.configuration(from: contents)
	}
	
	/// The bundle to be checked for updates.
	private let bundle: App.Bundle
	
	/// The repository providing update information as fallback.
	private let repository: UpdateRepository?
	
	/// The update fetched during the checking operation.
	private var update: App.Update?
	
	/// The task loading the update feed.
	private var task: URLSessionDataTask?
	
	required init(with bundle: App.Bundle, repository: UpdateRepository?, completionBlock: @escaping UpdateCheckerCompletionBlock) {
		self.bundle = bundle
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
			checkFeed(fallback: nil)
			return
		}
		
		HomebrewCheckerOperation.lookUpUpdate(for: bundle, in: repository) { homebrewUpdate in
			// Apps managed by Homebrew are updated by Homebrew
			if let homebrewUpdate, homebrewUpdate.usesBuiltInUpdater {
				self.update = homebrewUpdate
				self.finish()
				return
			}
			
			self.checkFeed(fallback: homebrewUpdate)
		}
	}
	
	override func cancel() {
		super.cancel()
		task?.cancel()
	}
	
	/// Loads the update feed of the app. The given update is used if the feed can't be loaded.
	private func checkFeed(fallback: App.Update?) {
		guard !isCancelled, let configuration = Self.configuration(forAppAt: bundle.fileURL) else {
			self.update = fallback
			self.finish()
			return
		}
		
		let request = URLRequest(url: configuration.feedURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
		let task = URLSession.shared.dataTask(with: request) { data, response, error in
			defer { self.finish() }
			
			guard let data, let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
				  let release = ElectronUpdateFeed.release(from: String(decoding: data, as: UTF8.self)) else {
				self.update = fallback
				return
			}
			
			self.update = self.makeUpdate(for: release, configuration: configuration)
		}
		
		self.task = task
		task.resume()
	}
	
	/// Returns the update described by the given release.
	private func makeUpdate(for release: ElectronUpdateFeed.Release, configuration: ElectronUpdateFeed.Configuration) -> App.Update {
		let minimumOSVersion = release.minimumSystemVersion.flatMap { try? OperatingSystemVersion(string: $0) }
		
		var releaseNotes: App.Update.ReleaseNotes?
		if let notes = release.releaseNotes {
			releaseNotes = .html(string: ElectronUpdateFeed.html(fromReleaseNotes: notes))
		} else if let url = configuration.releaseNotesURL {
			releaseNotes = .url(url: url)
		}
		
		// Electron apps install updates themselves once they are opened
		return App.Update(app: bundle, remoteVersion: Version(versionNumber: release.version, buildNumber: nil), minimumOSVersion: minimumOSVersion, source: .electron, date: release.releaseDate, releaseNotes: releaseNotes, updateAction: .external(label: bundle.name, block: { app in
			app.open()
		}))
	}
	
}
