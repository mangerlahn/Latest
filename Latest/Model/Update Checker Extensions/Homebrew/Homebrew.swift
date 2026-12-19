//
//  Homebrew.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Foundation

/// A local installation of the Homebrew package manager.
struct Homebrew {
	
	/// The location of the `brew` executable.
	let executableURL: URL
	
	/// Installation prefixes used by Homebrew. The default prefix on Apple silicon comes first.
	private static let prefixes = ["/opt/homebrew", "/usr/local"]
	
	/// Returns the Homebrew installation that installed the cask with the given token, if any.
	static func installation(managingCask token: String) -> Homebrew? {
		// Cask tokens never contain path separators. Reject anything else.
		guard !token.isEmpty, !token.contains("/"), token != ".", token != ".." else { return nil }
		
		let fileManager = FileManager.default
		for prefix in prefixes {
			let prefixURL = URL(fileURLWithPath: prefix, isDirectory: true)
			let executableURL = prefixURL.appendingPathComponent("bin").appendingPathComponent("brew")
			let caskURL = prefixURL.appendingPathComponent("Caskroom").appendingPathComponent(token)
			
			if fileManager.isExecutableFile(atPath: executableURL.path) && fileManager.fileExists(atPath: caskURL.path) {
				return Homebrew(executableURL: executableURL)
			}
		}
		
		return nil
	}
	
	/// Returns the Homebrew installation that should be used for updating the app described by the given entry.
	///
	/// Returns `nil` if the app was not installed using Homebrew, if the cask can't be upgraded without user interaction, or if the user turned off
	/// updating apps using Homebrew.
	static func installation(forUpdating entry: UpdateRepository.Entry) -> Homebrew? {
		guard UpdateCheckSettings.shared.updatesAppsUsingHomebrew, !entry.requiresInstaller else { return nil }
		return installation(managingCask: entry.token)
	}
	
}
