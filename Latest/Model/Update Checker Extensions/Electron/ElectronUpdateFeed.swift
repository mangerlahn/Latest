//
//  ElectronUpdateFeed.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Foundation

/// Update information published by Electron apps that use the auto updater of electron-builder (`electron-updater`).
///
/// These apps include their update configuration in `Contents/Resources/app-update.yml`. It describes where the update feed is located: a small
/// YAML file (`latest-mac.yml`) which names the newest available version of the app.
enum ElectronUpdateFeed {
	
	/// Describes where the update feed of an app is located.
	struct Configuration: Equatable {
		
		/// The location of the update feed.
		let feedURL: URL
		
		/// The location of a page listing release notes for the newest version, if known.
		let releaseNotesURL: URL?
		
	}
	
	/// The newest release described by an update feed.
	struct Release: Equatable {
		
		/// The version of the release.
		let version: String
		
		/// The date the release was published.
		let releaseDate: Date?
		
		/// Release notes, if included in the feed.
		let releaseNotes: String?
		
		/// The minimum version of macOS required by the release.
		let minimumSystemVersion: String?
		
	}
	
	/// Returns the location of the update configuration within the app at the given URL.
	static func configurationURL(forAppAt appURL: URL) -> URL {
		return appURL.appendingPathComponent("Contents").appendingPathComponent("Resources").appendingPathComponent("app-update.yml")
	}
	
	
	// MARK: - Configuration
	
	/// Parses the contents of an `app-update.yml` file.
	///
	/// Returns `nil` if the update feed can't be determined, for example because it is hosted in a private repository.
	static func configuration(from string: String) -> Configuration? {
		let values = YAML.topLevelValues(in: string)
		
		let channel = values["channel"].flatMap { $0.isEmpty ? nil : $0 } ?? "latest"
		let feedName = "\(channel)-mac.yml"
		
		switch values["provider"]?.lowercased() {
		case "generic":
			// Placeholders like ${arch} are resolved by the app at runtime and can't be used here.
			guard let urlString = values["url"], !urlString.contains("${"), let baseURL = webURL(from: urlString) else {
				return nil
			}
			
			return Configuration(feedURL: baseURL.appendingPathComponent(feedName), releaseNotesURL: nil)
			
		case "github":
			// Private repositories require an access token
			guard values["private"]?.lowercased() != "true",
				  let owner = values["owner"], isValidPathComponent(owner),
				  let repository = values["repo"], isValidPathComponent(repository) else {
				return nil
			}
			
			let host = values["host"] ?? "github.com"
			guard let releasesURL = webURL(from: "https://\(host)/\(owner)/\(repository)/releases") else {
				return nil
			}
			
			let latestReleaseURL = releasesURL.appendingPathComponent("latest")
			return Configuration(feedURL: latestReleaseURL.appendingPathComponent("download").appendingPathComponent(feedName), releaseNotesURL: latestReleaseURL)
			
		case "s3":
			// Only the default endpoint is supported. Bucket names containing dots require region specific endpoints.
			guard values["endpoint"] == nil, values["accelerate"]?.lowercased() != "true",
				  let bucket = values["bucket"], isValidHostLabel(bucket),
				  let baseURL = webURL(from: "https://\(bucket).s3.amazonaws.com") else {
				return nil
			}
			
			return Configuration(feedURL: appending(path: values["path"], to: baseURL).appendingPathComponent(feedName), releaseNotesURL: nil)
			
		case "spaces":
			guard let name = values["name"], isValidHostLabel(name),
				  let region = values["region"], isValidHostLabel(region),
				  let baseURL = webURL(from: "https://\(name).\(region).digitaloceanspaces.com") else {
				return nil
			}
			
			return Configuration(feedURL: appending(path: values["path"], to: baseURL).appendingPathComponent(feedName), releaseNotesURL: nil)
			
		default:
			return nil
		}
	}
	
	/// Returns a URL for the given string, if it describes a web location.
	private static func webURL(from string: String) -> URL? {
		guard let url = URL(string: string), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host != nil else {
			return nil
		}
		
		return url
	}
	
	/// Appends the components of the given path to the given URL.
	private static func appending(path: String?, to url: URL) -> URL {
		let components = (path ?? "").split(separator: "/").map(String.init).filter { !$0.isEmpty && $0 != "." && $0 != ".." }
		return components.reduce(url) { $0.appendingPathComponent($1) }
	}
	
	/// Whether the given string may be used as a single path component.
	private static func isValidPathComponent(_ string: String) -> Bool {
		return !string.isEmpty && string != "." && string != ".." && string.rangeOfCharacter(from: CharacterSet(charactersIn: "/?#%\\ ")) == nil
	}
	
	/// Whether the given string may be used as a single label of a host name.
	private static func isValidHostLabel(_ string: String) -> Bool {
		let allowedCharacters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-")
		return !string.isEmpty && string.lowercased().unicodeScalars.allSatisfy { allowedCharacters.contains($0) }
	}
	
	
	// MARK: - Release
	
	/// Parses the contents of an update feed, like `latest-mac.yml`.
	static func release(from string: String) -> Release? {
		let values = YAML.topLevelValues(in: string)
		
		guard let version = values["version"], !version.isEmpty else {
			return nil
		}
		
		let releaseNotes = values["releaseNotes"].flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
		let minimumSystemVersion = values["minimumSystemVersion"].flatMap { $0.isEmpty ? nil : $0 }
		
		return Release(version: version, releaseDate: values["releaseDate"].flatMap(date(from:)), releaseNotes: releaseNotes, minimumSystemVersion: minimumSystemVersion)
	}
	
	/// Parses the given ISO 8601 date, with or without fractional seconds.
	private static func date(from string: String) -> Date? {
		let formatter = ISO8601DateFormatter()
		formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
		if let date = formatter.date(from: string) {
			return date
		}
		
		formatter.formatOptions = [.withInternetDateTime]
		return formatter.date(from: string)
	}
	
	/// Returns the given release notes as HTML.
	///
	/// Release notes taken from GitHub releases are HTML already. Plain text notes are escaped and line breaks are preserved.
	static func html(fromReleaseNotes releaseNotes: String) -> String {
		let containsMarkup = ["</", "<br", "<p>", "<ul>", "<li>"].contains { releaseNotes.range(of: $0, options: .caseInsensitive) != nil }
		guard !containsMarkup else {
			return releaseNotes
		}
		
		return releaseNotes
			.replacingOccurrences(of: "&", with: "&amp;")
			.replacingOccurrences(of: "<", with: "&lt;")
			.replacingOccurrences(of: ">", with: "&gt;")
			.replacingOccurrences(of: "\n", with: "<br>")
	}
	
}


// MARK: - YAML

extension ElectronUpdateFeed {
	
	/// A minimal reader for the YAML files written by electron-builder.
	///
	/// Only top-level keys with scalar values are read. Supported are plain, single- and double-quoted scalars on a single line, as well as literal
	/// (`|`) and folded (`>`) block scalars. Keys whose value is a nested list or mapping are skipped.
	enum YAML {
		
		/// Returns the scalar values of all top-level keys in the given document.
		static func topLevelValues(in document: String) -> [String: String] {
			let lines = document
				.replacingOccurrences(of: "\r\n", with: "\n")
				.replacingOccurrences(of: "\r", with: "\n")
				.trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}"))
				.components(separatedBy: "\n")
			
			var values = [String: String]()
			var index = 0
			while index < lines.count {
				let line = lines[index]
				index += 1
				
				guard let pair = keyValuePair(in: line) else { continue }
				let (key, rawValue) = pair
				
				// Block scalars span the following, indented lines
				if let style = rawValue.first, style == "|" || style == ">" {
					var blockLines = [String]()
					while index < lines.count, lines[index].isEmpty || lines[index].first == " " || lines[index].first == "\t" {
						blockLines.append(lines[index])
						index += 1
					}
					
					values[key] = blockScalar(from: blockLines, indicator: rawValue)
					continue
				}
				
				if let value = scalar(from: rawValue) {
					values[key] = value
				}
			}
			
			return values
		}
		
		/// Returns the key and the raw value of a top-level mapping entry in the given line.
		private static func keyValuePair(in line: String) -> (key: String, value: String)? {
			guard let first = line.first, !first.isWhitespace, first != "#", first != "-",
				  let separatorRange = line.range(of: ":") else {
				return nil
			}
			
			let key = String(line[..<separatorRange.lowerBound]).trimmingCharacters(in: .whitespaces)
			let value = String(line[separatorRange.upperBound...])
			
			// The separator must be followed by whitespace or the end of the line
			guard !key.isEmpty, value.isEmpty || value.first == " " || value.first == "\t" else {
				return nil
			}
			
			return (key, value.trimmingCharacters(in: .whitespaces))
		}
		
		/// Returns the value of the given single-line scalar.
		private static func scalar(from rawValue: String) -> String? {
			guard let first = rawValue.first else {
				// Empty values introduce nested collections, which aren't supported
				return nil
			}
			
			switch first {
			case "'":
				guard let end = closingQuote(in: rawValue, quote: "'") else { return nil }
				return String(rawValue[rawValue.index(after: rawValue.startIndex)..<end]).replacingOccurrences(of: "''", with: "'")
				
			case "\"":
				guard let end = closingQuote(in: rawValue, quote: "\"") else { return nil }
				return unescaped(String(rawValue[rawValue.index(after: rawValue.startIndex)..<end]))
				
			case "[", "{", "&", "*", "!":
				// Flow collections, anchors, aliases and tags aren't supported
				return nil
				
			default:
				// Remove trailing comments
				var value = rawValue
				if let commentRange = value.range(of: " #") {
					value = String(value[..<commentRange.lowerBound])
				}
				
				return value.trimmingCharacters(in: .whitespaces)
			}
		}
		
		/// Returns the index of the quote that closes the quoted scalar in the given string.
		private static func closingQuote(in string: String, quote: Character) -> String.Index? {
			var index = string.index(after: string.startIndex)
			while index < string.endIndex {
				let character = string[index]
				let next = string.index(after: index)
				
				if quote == "\"" && character == "\\" {
					// Skip escaped characters
					index = next < string.endIndex ? string.index(after: next) : next
					continue
				}
				
				if character == quote {
					// Two single quotes represent one quote within the scalar
					if quote == "'" && next < string.endIndex && string[next] == "'" {
						index = string.index(after: next)
						continue
					}
					
					return index
				}
				
				index = next
			}
			
			return nil
		}
		
		/// Resolves common escape sequences of double-quoted scalars.
		private static func unescaped(_ string: String) -> String {
			var result = ""
			var iterator = string.makeIterator()
			while let character = iterator.next() {
				guard character == "\\", let escaped = iterator.next() else {
					result.append(character)
					continue
				}
				
				switch escaped {
				case "n": result.append("\n")
				case "t": result.append("\t")
				case "r": result.append("\r")
				case "\"": result.append("\"")
				case "\\": result.append("\\")
				case "/": result.append("/")
				default:
					result.append("\\")
					result.append(escaped)
				}
			}
			
			return result
		}
		
		/// Returns the value of a block scalar with the given lines and header.
		private static func blockScalar(from lines: [String], indicator: String) -> String {
			// Determine the indentation from the first line containing text
			let indentation = lines.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }?.prefix { $0 == " " || $0 == "\t" }.count ?? 0
			let contentLines = lines.map { line in
				String(line.dropFirst(min(indentation, line.prefix { $0 == " " || $0 == "\t" }.count)))
			}
			
			let text: String
			if indicator.hasPrefix(">") {
				// Folded style: Lines are joined by spaces, empty lines become line breaks
				var folded = ""
				for line in contentLines {
					if line.isEmpty {
						folded.append("\n")
					} else if folded.isEmpty || folded.hasSuffix("\n") {
						folded.append(line)
					} else {
						folded.append(" " + line)
					}
				}
				text = folded
			} else {
				text = contentLines.joined(separator: "\n")
			}
			
			// Chomping: "-" strips trailing line breaks, "+" keeps them, the default keeps a single one
			let trimmed = text.replacingOccurrences(of: "\\n+$", with: "", options: .regularExpression)
			if indicator.contains("-") {
				return trimmed
			} else if indicator.contains("+") {
				return text
			}
			
			return trimmed.isEmpty ? "" : trimmed + "\n"
		}
		
	}
	
}
