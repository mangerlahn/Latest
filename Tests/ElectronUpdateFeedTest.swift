//
//  ElectronUpdateFeedTest.swift
//  Latest Tests
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import XCTest
@testable import Latest

/// Tests reading the update configuration and feeds of Electron apps.
class ElectronUpdateFeedTest: XCTestCase {
	
	// MARK: - Configuration
	
	func testGenericProvider() {
		let configuration = ElectronUpdateFeed.configuration(from: """
		provider: generic
		url: https://downloads.example.com/desktop
		updaterCacheDirName: example-updater
		""")
		
		XCTAssertEqual(configuration?.feedURL, URL(string: "https://downloads.example.com/desktop/latest-mac.yml"))
		XCTAssertNil(configuration?.releaseNotesURL)
	}
	
	func testGenericProviderWithTrailingSlashAndChannel() {
		let configuration = ElectronUpdateFeed.configuration(from: """
		provider: generic
		url: 'https://downloads.example.com/desktop/'
		channel: beta
		""")
		
		XCTAssertEqual(configuration?.feedURL, URL(string: "https://downloads.example.com/desktop/beta-mac.yml"))
	}
	
	func testGenericProviderWithPlaceholderIsUnsupported() {
		XCTAssertNil(ElectronUpdateFeed.configuration(from: """
		provider: generic
		url: https://downloads.example.com/${arch}
		"""))
	}
	
	func testGitHubProvider() {
		let configuration = ElectronUpdateFeed.configuration(from: """
		owner: example
		repo: example-desktop
		provider: github
		""")
		
		XCTAssertEqual(configuration?.feedURL, URL(string: "https://github.com/example/example-desktop/releases/latest/download/latest-mac.yml"))
		XCTAssertEqual(configuration?.releaseNotesURL, URL(string: "https://github.com/example/example-desktop/releases/latest"))
	}
	
	func testPrivateGitHubProviderIsUnsupported() {
		XCTAssertNil(ElectronUpdateFeed.configuration(from: """
		owner: example
		repo: example-desktop
		provider: github
		private: true
		"""))
	}
	
	func testGitHubProviderRejectsInvalidRepositoryNames() {
		XCTAssertNil(ElectronUpdateFeed.configuration(from: """
		owner: example
		repo: ../other
		provider: github
		"""))
	}
	
	func testS3Provider() {
		let configuration = ElectronUpdateFeed.configuration(from: """
		provider: s3
		bucket: example-releases
		path: /mac/stable/
		""")
		
		XCTAssertEqual(configuration?.feedURL, URL(string: "https://example-releases.s3.amazonaws.com/mac/stable/latest-mac.yml"))
	}
	
	func testSpacesProvider() {
		let configuration = ElectronUpdateFeed.configuration(from: """
		provider: spaces
		name: example
		region: nyc3
		""")
		
		XCTAssertEqual(configuration?.feedURL, URL(string: "https://example.nyc3.digitaloceanspaces.com/latest-mac.yml"))
	}
	
	func testUnknownProviderIsUnsupported() {
		XCTAssertNil(ElectronUpdateFeed.configuration(from: "provider: custom\nupdateProvider: ExampleProvider"))
		XCTAssertNil(ElectronUpdateFeed.configuration(from: ""))
	}
	
	
	// MARK: - Release
	
	func testReleaseParsing() {
		let release = ElectronUpdateFeed.release(from: """
		version: 2.4.1
		files:
		  - url: Example-2.4.1-universal-mac.zip
		    sha512: abc==
		    size: 1234
		path: Example-2.4.1-universal-mac.zip
		sha512: abc==
		releaseDate: '2026-11-03T09:41:12.123Z'
		""")
		
		XCTAssertEqual(release?.version, "2.4.1")
		XCTAssertEqual(release?.releaseDate?.timeIntervalSince1970 ?? 0, 1793698872.123, accuracy: 0.001)
		XCTAssertNil(release?.releaseNotes)
		XCTAssertNil(release?.minimumSystemVersion)
	}
	
	func testReleaseWithoutVersionIsInvalid() {
		XCTAssertNil(ElectronUpdateFeed.release(from: "path: Example.zip\nsha512: abc=="))
	}
	
	func testReleaseNotesAndMinimumSystemVersion() {
		let release = ElectronUpdateFeed.release(from: """
		version: "3.0.0-beta.2" # Comment
		releaseDate: 2026-11-03T09:41:12Z
		minimumSystemVersion: 12.0.0
		releaseNotes: |-
		  <ul>
		    <li>Faster sync</li>
		  </ul>
		sha512: abc==
		""")
		
		XCTAssertEqual(release?.version, "3.0.0-beta.2")
		XCTAssertEqual(release?.releaseDate, Date(timeIntervalSince1970: 1793698872))
		XCTAssertEqual(release?.minimumSystemVersion, "12.0.0")
		XCTAssertEqual(release?.releaseNotes, "<ul>\n  <li>Faster sync</li>\n</ul>")
	}
	
	func testFoldedReleaseNotes() {
		let release = ElectronUpdateFeed.release(from: """
		version: 1.0.0
		releaseNotes: >
		  Fixes a crash
		  on launch.
		
		  Improves performance.
		""")
		
		XCTAssertEqual(release?.releaseNotes, "Fixes a crash on launch.\nImproves performance.\n")
	}
	
	func testQuotedScalars() {
		let release = ElectronUpdateFeed.release(from: """
		version: '1.2.3'
		releaseNotes: 'It''s here: "quotes" and # signs'
		""")
		
		XCTAssertEqual(release?.version, "1.2.3")
		XCTAssertEqual(release?.releaseNotes, "It's here: \"quotes\" and # signs")
	}
	
	func testPlainTextReleaseNotesAreConvertedToHTML() {
		XCTAssertEqual(ElectronUpdateFeed.html(fromReleaseNotes: "Fixes <bugs> & crashes\nFaster"), "Fixes &lt;bugs&gt; &amp; crashes<br>Faster")
		XCTAssertEqual(ElectronUpdateFeed.html(fromReleaseNotes: "<p>Already HTML</p>"), "<p>Already HTML</p>")
	}
	
}
