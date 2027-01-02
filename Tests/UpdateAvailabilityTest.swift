//
//  UpdateAvailabilityTest.swift
//  Latest Tests
//
//  Created by Max Langer on 02.01.27.
//  Copyright © 2027 Max Langer. All rights reserved.
//

import XCTest
@testable import Latest

final class UpdateAvailabilityTest: XCTestCase {

	private func makeApp(local: Version, remote: Version, source: App.Source) -> App {
		let bundle = App.Bundle(
			version: local,
			name: "TestApp",
			bundleIdentifier: "com.example.TestApp",
			fileURL: URL(fileURLWithPath: "/Applications/TestApp.app"),
			source: source
		)
		let update = App.Update(
			app: bundle,
			remoteVersion: remote,
			minimumOSVersion: nil,
			source: source,
			date: nil,
			releaseNotes: nil,
			updateAction: .external(label: "TestApp", block: { _ in })
		)
		return App(bundle: bundle, update: .success(update), isIgnored: false)
	}

	func testHomebrewIgnoresMismatchedBuildSuffixWhenVersionMatches() {
		let local = Version(versionNumber: "26.11.0.2030", buildNumber: "0.2030")
		let remote = VersionParser.parse(combinedVersionNumber: "26.11.0.2030,121941")

		let app = makeApp(local: local, remote: remote, source: .homebrew)
		XCTAssertFalse(app.updateAvailable)
		XCTAssertEqual(app.localizedVersionInformation?.combined(includeNew: app.updateAvailable), "Version: 26.11.0.2030")
	}

	func testHomebrewDetectsNewerMarketingVersionRegardlessOfSuffix() {
		let yandexLocal = Version(versionNumber: "26.11.0.2030", buildNumber: "0.2030")
		let yandexRemote = VersionParser.parse(combinedVersionNumber: "26.12.1.2546,125582")
		XCTAssertTrue(makeApp(local: yandexLocal, remote: yandexRemote, source: .homebrew).updateAvailable)

		// Smaller remote suffix must not hide a newer marketing version.
		let local = Version(versionNumber: "1.2.3", buildNumber: "500")
		let remote = VersionParser.parse(combinedVersionNumber: "1.2.4,12")
		XCTAssertTrue(makeApp(local: local, remote: remote, source: .homebrew).updateAvailable)

		// Larger remote suffix must not make an older marketing version look newer.
		let olderRemote = VersionParser.parse(combinedVersionNumber: "1.2.2,999999")
		XCTAssertFalse(makeApp(local: local, remote: olderRemote, source: .homebrew).updateAvailable)
	}

	func testHomebrewSameMarketingVersionEdgeCases() {
		XCTAssertFalse(makeApp(
			local: Version(versionNumber: "1.2.3", buildNumber: "455"),
			remote: VersionParser.parse(combinedVersionNumber: "1.2.3,456"),
			source: .homebrew
		).updateAvailable)

		XCTAssertFalse(makeApp(
			local: Version(versionNumber: "1.2.3", buildNumber: "456"),
			remote: VersionParser.parse(combinedVersionNumber: "1.2.3,456"),
			source: .homebrew
		).updateAvailable)

		XCTAssertFalse(makeApp(
			local: Version(versionNumber: "1.2.3", buildNumber: "2024.1"),
			remote: VersionParser.parse(combinedVersionNumber: "1.2.3,abc123def"),
			source: .homebrew
		).updateAvailable)

		XCTAssertFalse(makeApp(
			local: Version(versionNumber: "26.11.0.2030", buildNumber: "0.2030"),
			remote: VersionParser.parse(combinedVersionNumber: "26.11.0.2030"),
			source: .homebrew
		).updateAvailable)
	}

	func testHomebrewFallsBackToBuildNumberWhenVersionNumberMissing() {
		XCTAssertTrue(makeApp(
			local: Version(versionNumber: nil, buildNumber: "100"),
			remote: Version(versionNumber: nil, buildNumber: "101"),
			source: .homebrew
		).updateAvailable)

		XCTAssertFalse(makeApp(
			local: Version(versionNumber: nil, buildNumber: "101"),
			remote: Version(versionNumber: nil, buildNumber: "100"),
			source: .homebrew
		).updateAvailable)

		// Empty leading component before comma (e.g. ",123") must also fall back.
		XCTAssertTrue(makeApp(
			local: Version(versionNumber: "", buildNumber: "100"),
			remote: VersionParser.parse(combinedVersionNumber: ",123"),
			source: .homebrew
		).updateAvailable)
	}

	func testSparklePreservesBuildNumberComparison() {
		let local = Version(versionNumber: "2.1.5", buildNumber: "215")
		let newerBuild = Version(versionNumber: "2.1.5", buildNumber: "216")
		let sameBuild = Version(versionNumber: "2.1.5", buildNumber: "215")

		XCTAssertTrue(makeApp(local: local, remote: newerBuild, source: .sparkle).updateAvailable)
		XCTAssertFalse(makeApp(local: local, remote: sameBuild, source: .sparkle).updateAvailable)
	}

	func testMacAppStoreComparisonUnaffected() {
		let local = Version(versionNumber: "2.1.5", buildNumber: "215")
		XCTAssertFalse(makeApp(local: local, remote: Version(versionNumber: "2.1.5", buildNumber: nil), source: .appStore).updateAvailable)
		XCTAssertTrue(makeApp(local: local, remote: Version(versionNumber: "2.1.6", buildNumber: nil), source: .appStore).updateAvailable)
	}

}
