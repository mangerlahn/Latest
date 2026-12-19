//
//  Sparkle.swift
//  Latest
//
//  Created by Max Langer on 23.04.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

import Foundation

struct Sparke {
	
	/// Returns the Sparkle feed url for the app at the given URL, if available.
	static func feedURL(from bundle: Bundle) -> URL? {
		guard let information = bundle.infoDictionary, let identifier = bundle.bundleIdentifier else {
			return nil
		}

		if let urlString = information["SUFeedURL"] as? String, let feedURL = URL(string: urlString.unquoted)  {
			return feedURL
		}
		
		let frameworksURL = URL(fileURLWithPath: bundle.bundlePath, isDirectory: true).appendingPathComponent("Contents").appendingPathComponent("Frameworks")
		let frameworks = (try? FileManager.default.contentsOfDirectory(atPath: frameworksURL.path)) ?? []
		
		// Some apps set their feed at runtime. Sparkle stores such feeds in the app's preferences.
		if frameworks.contains("Sparkle.framework"), let feedURL = storedFeedURL(forAppWith: identifier) {
			return feedURL
		}
		
		// Maybe the app is built using DevMate. If so, lets get the appcast from their servers.
		guard frameworks.contains(where: { $0.contains("DevMateKit") }), var feedURL = URL(string: "https://updates.devmate.com") else {
			return nil
		}
		
		feedURL.appendPathComponent(identifier)
		feedURL.appendPathExtension("xml")
		
		return feedURL
	}
	
	/// Returns the feed url stored in the preferences of the app with the given bundle identifier, if available.
	///
	/// Apps that configure Sparkle in code (for example with `-[SUUpdater setFeedURL:]`) don't include the feed in their Info.plist. Sparkle
	/// writes these feeds to the app's user defaults instead.
	private static func storedFeedURL(forAppWith identifier: String) -> URL? {
		guard let urlString = CFPreferencesCopyAppValue("SUFeedURL" as CFString, identifier as CFString) as? String,
			  let feedURL = URL(string: urlString.unquoted), let scheme = feedURL.scheme?.lowercased(), ["http", "https"].contains(scheme) else {
			return nil
		}
		
		return feedURL
	}
	
}

fileprivate extension String {
	
	/// Returns the string with quotation marks trimmed.
	var unquoted: String {
		return NSString(string: self).trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
	}
	
}
