//
//  UpdateRepositoryEntryTest.swift
//  Latest Tests
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import XCTest
@testable import Latest

/// Tests decoding Homebrew casks and matching them with installed apps.
class UpdateRepositoryEntryTest: XCTestCase {
	
	private let casks = """
	[
		{
			"token": "example",
			"version": "2.0.1",
			"depends_on": { "macos": { ">=": ["13"] } },
			"artifacts": [
				{ "app": ["Example.app"] },
				{ "uninstall": [{ "quit": "com.example.app" }] },
				{ "zap": [{ "trash": ["~/Library/Preferences/com.example.app.plist"] }] }
			]
		},
		{
			"token": "example-tools",
			"version": "1.4",
			"depends_on": {},
			"artifacts": [
				{ "pkg": ["ExampleTools.pkg"] },
				{ "uninstall": [{ "pkgutil": "com.example.tools.pkg", "quit": ["com.example.tools", "com.example.tools.helper"] }] }
			]
		},
		{
			"token": "renamed",
			"version": "5.0",
			"depends_on": {},
			"artifacts": [
				{ "app": ["New Name.app"] },
				{ "uninstall": [{ "quit": "com.example.renamed" }] }
			]
		},
		{
			"token": "shared-one",
			"version": "1.0",
			"depends_on": {},
			"artifacts": [
				{ "app": ["Shared One.app"] },
				{ "uninstall": [{ "quit": "com.example.shared" }] }
			]
		},
		{
			"token": "shared-two",
			"version": "1.0",
			"depends_on": {},
			"artifacts": [
				{ "app": ["Shared Two.app"] },
				{ "uninstall": [{ "quit": "com.example.shared" }] }
			]
		}
	]
	"""
	
	private func entries() throws -> [UpdateRepository.Entry] {
		return try JSONDecoder().decode([UpdateRepository.Entry].self, from: Data(casks.utf8))
	}
	
	
	// MARK: - Decoding
	
	func testDecodingApp() throws {
		let entry = try XCTUnwrap(entries().first { $0.token == "example" })
		
		XCTAssertEqual(entry.names, ["Example.app"])
		XCTAssertEqual(entry.applicationIdentifiers, ["com.example.app"])
		XCTAssertTrue(entry.bundleIdentifiers.contains("com.example.app"))
		XCTAssertFalse(entry.requiresInstaller)
		XCTAssertEqual(entry.minimumOSVersion?.majorVersion, 13)
	}
	
	func testDecodingInstallerPackage() throws {
		let entry = try XCTUnwrap(entries().first { $0.token == "example-tools" })
		
		XCTAssertTrue(entry.requiresInstaller)
		XCTAssertEqual(entry.applicationIdentifiers, ["com.example.tools", "com.example.tools.helper"])
		XCTAssertTrue(entry.bundleIdentifiers.contains("com.example.tools.pkg"))
		XCTAssertNil(entry.minimumOSVersion)
	}
	
	
	// MARK: - Matching
	
	func testMatchingByName() throws {
		let entry = UpdateRepository.entry(forAppNamed: "example.app", bundleIdentifier: "com.other.identifier", in: try entries())
		XCTAssertEqual(entry?.token, "example")
	}
	
	func testMatchingRenamedAppByIdentifier() throws {
		let entry = UpdateRepository.entry(forAppNamed: "Old Name.app", bundleIdentifier: "com.example.renamed", in: try entries())
		XCTAssertEqual(entry?.token, "renamed")
	}
	
	func testAmbiguousIdentifierIsNotMatched() throws {
		XCTAssertNil(UpdateRepository.entry(forAppNamed: "Shared.app", bundleIdentifier: "com.example.shared", in: try entries()))
	}
	
	func testUnknownAppIsNotMatched() throws {
		XCTAssertNil(UpdateRepository.entry(forAppNamed: "Unknown.app", bundleIdentifier: "com.example.unknown", in: try entries()))
	}
	
}
