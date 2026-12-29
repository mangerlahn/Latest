//
//  ReleaseNotesProviderTest.swift
//  Latest Tests
//

import AppKit
import XCTest
@testable import Latest

final class ReleaseNotesProviderTest: XCTestCase {

	private let provider = ReleaseNotesProvider()

	private func app(with notes: App.Update.ReleaseNotes) -> App {
		let version = Version(versionNumber: "1.0", buildNumber: nil)
		let bundle = App.Bundle(version: version, name: "Example", bundleIdentifier: "org.example.app",
								fileURL: URL(fileURLWithPath: "/Applications/Example.app"), source: .sparkle)
		let update = App.Update(app: bundle, remoteVersion: version, minimumOSVersion: nil, source: .sparkle,
								date: nil, releaseNotes: notes, updateAction: .builtIn { _ in })
		return App(bundle: bundle, update: .success(update), isIgnored: false)
	}

	func testHTMLReturnsAsynchronouslyAndResolvesLinks() {
		let loaded = expectation(description: "HTML converted")
		let baseURL = URL(string: "https://example.org/releases/")!
		var returned = false
		ReleaseNotesConverter.convert(html: "<a href='details'>Details</a>", baseURL: baseURL) { result in
			defer { loaded.fulfill() }
			XCTAssertTrue(returned)
			XCTAssertTrue(Thread.isMainThread)
			guard case .success(let notes) = result, notes.length > 0 else {
				return XCTFail("Expected release notes, got \(result)")
			}
			let link = notes.attribute(.link, at: 0, effectiveRange: nil) as? URL
			XCTAssertEqual(link?.absoluteString, "https://example.org/releases/details")
		}
		returned = true
		wait(for: [loaded], timeout: 10)
	}

	func testNewRequestForSameAppSupersedesOldImport() {
		let loaded = expectation(description: "Latest request completed")
		provider.releaseNotes(for: app(with: .html(string: "<p>Old</p>"))) { _ in
			XCTFail("Superseded request completed")
		}

		let text = "First line\nSecond line"
		provider.releaseNotes(for: app(with: .encoded(data: Data(text.utf8)))) { result in
			XCTAssertEqual(try? result.get().string, text)
			loaded.fulfill()
		}
		wait(for: [loaded], timeout: 10)
	}

	func testScriptGeneratedReleaseNotes() {
		let loaded = expectation(description: "Rendered page updated")
		let html = """
			<body><video></video><p>Loading</p>
			<script>
				setTimeout(() => {
					const p = document.querySelector('p');
					for (let i = 0; i < 100; i++) p.textContent = 'Change ' + i;
					p.textContent = 'Final notes';
				}, 100);
			</script></body>
			"""
		let url = URL(string: "data:text/html;base64," + Data(html.utf8).base64EncodedString())!
		provider.releaseNotes(for: app(with: .url(url: url))) { result in
			XCTAssertTrue(Thread.isMainThread)
			switch result {
			case .success(let text):
				if text.string.contains("Final notes") {
					loaded.fulfill()
				}
			case .failure(let error):
				XCTFail("Unable to render notes: \(error)")
				loaded.fulfill()
			}
		}
		wait(for: [loaded], timeout: 10)
		provider.cancel()
	}
}
