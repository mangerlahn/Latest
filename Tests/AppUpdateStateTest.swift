//
//  AppUpdateStateTest.swift
//  Latest Tests
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import XCTest
@testable import Latest

/// Tests that the update state of apps follows changes to the installed app bundle.
class AppUpdateStateTest: XCTestCase {
	
	private let appURL = URL(fileURLWithPath: "/Applications/Example.app")
	
	private func bundle(version: String, build: String) -> App.Bundle {
		return App.Bundle(version: Version(versionNumber: version, buildNumber: build), name: "Example", bundleIdentifier: "com.example.app", fileURL: appURL, source: .sparkle)
	}
	
	private func update(for bundle: App.Bundle, version: String, build: String) -> App.Update {
		return App.Update(app: bundle, remoteVersion: Version(versionNumber: version, buildNumber: build), minimumOSVersion: nil, source: .sparkle, date: nil, releaseNotes: nil, updateAction: .builtIn(block: { _ in }))
	}
	
	func testUpdateIsReevaluatedForNewBundle() {
		let oldBundle = bundle(version: "1.0", build: "100")
		let app = App(bundle: oldBundle, update: .success(update(for: oldBundle, version: "1.1", build: "110")), isIgnored: false)
		XCTAssertTrue(app.updateAvailable)
		
		// The app has been updated to the version described by the update
		let updatedApp = app.with(bundle: bundle(version: "1.1", build: "110"))
		XCTAssertFalse(updatedApp.updateAvailable)
		XCTAssertEqual(updatedApp.version, Version(versionNumber: "1.1", buildNumber: "110"))
		
		// The update information itself is kept
		XCTAssertEqual(updatedApp.remoteVersion, Version(versionNumber: "1.1", buildNumber: "110"))
	}
	
	func testUpdateRemainsAvailableForOlderBundle() {
		let oldBundle = bundle(version: "1.0", build: "100")
		let app = App(bundle: oldBundle, update: .success(update(for: oldBundle, version: "1.2", build: "120")), isIgnored: false)
		
		// An intermediate update does not reach the newest version
		let updatedApp = app.with(bundle: bundle(version: "1.1", build: "110"))
		XCTAssertTrue(updatedApp.updateAvailable)
	}
	
	func testIgnoredStateKeepsUpdateInformation() {
		let oldBundle = bundle(version: "1.0", build: "100")
		let app = App(bundle: oldBundle, update: .success(update(for: oldBundle, version: "1.1", build: "110")), isIgnored: false)
		
		let ignoredApp = app.with(ignoredState: true)
		XCTAssertTrue(ignoredApp.isIgnored)
		XCTAssertTrue(ignoredApp.updateAvailable)
	}
	
	func testDataStoreAppliesUpdatesToCurrentBundle() {
		let dataStore = AppDataStore()
		let oldBundle = bundle(version: "1.0", build: "100")
		
		_ = dataStore.set(appBundles: [oldBundle])
		XCTAssertEqual(dataStore.set(.success(update(for: oldBundle, version: "1.1", build: "110")), for: oldBundle)?.updateAvailable, true)
		XCTAssertEqual(dataStore.countOfAvailableUpdates(where: { _ in true }), 1)
		
		// The app is updated on disk. It is reported as changed and no longer has an update available.
		let newBundle = bundle(version: "1.1", build: "110")
		let changedApps = dataStore.set(appBundles: [newBundle])
		XCTAssertEqual(changedApps.count, 1)
		XCTAssertEqual(dataStore.countOfAvailableUpdates(where: { _ in true }), 0)
		
		// A late result of a check for the old bundle is applied to the new bundle
		let app = dataStore.set(.success(update(for: oldBundle, version: "1.1", build: "110")), for: oldBundle)
		XCTAssertEqual(app?.version, newBundle.version)
		XCTAssertEqual(app?.updateAvailable, false)
	}
	
	func testDataStoreIgnoresResultsForRemovedApps() {
		let dataStore = AppDataStore()
		let bundle = bundle(version: "1.0", build: "100")
		
		_ = dataStore.set(appBundles: [])
		XCTAssertNil(dataStore.set(.success(update(for: bundle, version: "1.1", build: "110")), for: bundle))
	}
	
	func testUnchangedBundlesAreNotReportedAsChanged() {
		let dataStore = AppDataStore()
		
		XCTAssertEqual(dataStore.set(appBundles: [bundle(version: "1.0", build: "100")]).count, 1)
		XCTAssertEqual(dataStore.set(appBundles: [bundle(version: "1.0", build: "100")]).count, 0)
	}
	
	func testAppStoreUpdatesOutsideLatestAreListed() {
		let includedAppsWithLimitedSupport = AppListSettings.shared.includeAppsWithLimitedSupport
		AppListSettings.shared.includeAppsWithLimitedSupport = false
		defer { AppListSettings.shared.includeAppsWithLimitedSupport = includedAppsWithLimitedSupport }
		
		func app(named name: String, source: App.Source) -> App {
			let bundle = App.Bundle(version: Version(versionNumber: "1.0", buildNumber: nil), name: name, bundleIdentifier: "com.example.\(name)", fileURL: URL(fileURLWithPath: "/Applications/\(name).app"), source: source)
			let update = App.Update(app: bundle, remoteVersion: Version(versionNumber: "1.1", buildNumber: nil), minimumOSVersion: nil, source: source, date: nil, releaseNotes: nil, updateAction: .external(label: name, block: { _ in }))
			return App(bundle: bundle, update: .success(update), isIgnored: false)
		}
		
		// App Store apps that are updated in the App Store have reliable update information
		let appStoreApp = app(named: "Store", source: .appStore)
		XCTAssertEqual(appStoreApp.supportState, .full)
		
		// Apps that update themselves have limited support
		let electronApp = app(named: "Electron", source: .electron)
		XCTAssertEqual(electronApp.supportState, .limited)
		
		let snapshot = AppListSnapshot(withApps: [appStoreApp, electronApp], filterQuery: nil)
		XCTAssertNotNil(snapshot.index(of: appStoreApp))
		XCTAssertNil(snapshot.index(of: electronApp))
	}
	
}
