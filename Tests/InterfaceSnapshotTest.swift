//
//  InterfaceSnapshotTest.swift
//  LatestTests
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import XCTest
@testable import Latest

/// Renders the main window and settings with sample apps, so that the interface can be reviewed without running the app.
///
/// The test only runs if the environment variable `LATEST_SNAPSHOT_DIR` points to a directory the images are written to. When running tests
/// with `xcodebuild`, pass it as `TEST_RUNNER_LATEST_SNAPSHOT_DIR`.
final class InterfaceSnapshotTest: XCTestCase {

	/// The directory images are written to.
	private var outputDirectory: URL!

	override func setUpWithError() throws {
		guard let path = ProcessInfo.processInfo.environment["LATEST_SNAPSHOT_DIR"], !path.isEmpty else {
			throw XCTSkip("Set LATEST_SNAPSHOT_DIR to render snapshots of the interface.")
		}

		outputDirectory = URL(fileURLWithPath: path, isDirectory: true)
		try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
	}


	// MARK: - Main Window

	func testRenderMainWindow() throws {
		let windowController = try XCTUnwrap(mainWindowController(), "The main window is not available.")
		let window = try XCTUnwrap(windowController.window)
		window.setContentSize(NSSize(width: 1060, height: 660))
		window.center()
		window.makeKeyAndOrderFront(nil)

		// Wait for the initial update check, so that it doesn't replace the sample apps
		wait(until: { !UpdateCheckCoordinator.shared.isCheckingForUpdates }, timeout: 120)

		// Show apps that are updated by opening them
		let includedAppsWithLimitedSupport = AppListSettings.shared.includeAppsWithLimitedSupport
		AppListSettings.shared.includeAppsWithLimitedSupport = true
		defer { AppListSettings.shared.includeAppsWithLimitedSupport = includedAppsWithLimitedSupport }
		
		let samples = SampleApps()
		let dataStore = try XCTUnwrap(UpdateCheckCoordinator.shared.appProvider as? AppDataStore)
		_ = dataStore.set(appBundles: Set(samples.bundles))
		samples.updates.forEach { bundle, update in
			_ = dataStore.set(.success(update), for: bundle)
		}

		let listController = windowController.listViewController
		wait(until: { listController.snapshot.apps.count == samples.bundles.count }, timeout: 10)

		// Available updates
		select(samples.ready, in: listController)
		try render(window, named: "main")
		try renderMenuBarExtra(named: "menubar")

		// Updates in progress, failed and finished updates
		let operations = [
			SnapshotUpdateOperation(identifier: samples.ready.identifier, bundleIdentifier: samples.ready.bundleIdentifier, state: .downloading(loadedSize: 41_200_000, totalSize: 66_400_000)),
			SnapshotUpdateOperation(identifier: samples.homebrew.identifier, bundleIdentifier: samples.homebrew.bundleIdentifier, state: .installing)
		]
		operations.forEach { UpdateQueue.shared.addOperation($0) }
		UpdateQueue.shared.recordFailure(NSError(domain: "LatestSnapshot", code: 1, userInfo: [NSLocalizedDescriptionKey: "The download could not be verified."]), for: samples.failing.identifier)
		UpdateQueue.shared.markAsRecentlyUpdated(samples.updated.identifier)

		wait(for: 2)
		select(samples.ready, in: listController)
		try render(window, named: "updating")

		select(samples.failing, in: listController)
		try render(window, named: "failed", appearances: [.aqua])
		try renderMenu(named: "menubar-updating-light")

		// Clean up
		operations.forEach { operation in
			operation.cancel()
			operation.finish()
		}
		UpdateQueue.shared.clearRecentlyUpdatedApps()
	}


	// MARK: - Settings

	func testRenderSettings() throws {
		let controller = GeneralSettingsViewController()
		let window = NSWindow(contentViewController: controller)
		window.styleMask = [.titled, .closable]
		window.title = controller.title ?? "General"
		window.makeKeyAndOrderFront(nil)

		try render(window, named: "settings")
		window.close()
	}


	// MARK: - Menu Bar

	/// Renders the menu bar extra and its menu in light and dark appearance.
	private func renderMenuBarExtra(named name: String) throws {
		let showedMenuBarExtra = UpdateCheckSettings.shared.showsMenuBarExtra
		UpdateCheckSettings.shared.showsMenuBarExtra = true
		defer { UpdateCheckSettings.shared.showsMenuBarExtra = showedMenuBarExtra }
		wait(until: { MenuBarController.shared.statusItem != nil }, timeout: 5)

		for appearance in [NSAppearance.Name.aqua, .darkAqua] {
			NSApp.appearance = NSAppearance(named: appearance)
			wait(for: 0.8)
			let suffix = appearance == .darkAqua ? "dark" : "light"

			let window = MenuBarController.shared.statusItem?.button?.window
			if let window, let image = windowServerImage(of: window) {
				try write(NSBitmapImageRep(cgImage: image), to: "\(name)-item-\(suffix).jpg")
			} else {
				print("Snapshot \(name)-item-\(suffix): the status item could not be captured, window number \(window?.windowNumber ?? 0).")
			}

			try renderMenu(named: "\(name)-\(suffix)")
		}

		NSApp.appearance = nil
	}

	/// Renders the menu of the menu bar extra by opening it and capturing its window.
	private func renderMenu(named name: String) throws {
		let menu = MenuBarController.shared.menu
		var image: CGImage?

		// An open menu runs its own event loop. Capture the menu from within that loop, then close it.
		let captureTimer = Timer(timeInterval: 1, repeats: false) { _ in
			image = self.menuWindowImage()
			menu.cancelTracking()
		}
		let fallbackTimer = Timer(timeInterval: 4, repeats: false) { _ in
			menu.cancelTrackingWithoutAnimation()
		}
		RunLoop.main.add(captureTimer, forMode: .common)
		RunLoop.main.add(fallbackTimer, forMode: .common)

		let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
		menu.popUp(positioning: nil, at: NSPoint(x: screenFrame.midX, y: screenFrame.maxY - 10), in: nil)
		fallbackTimer.invalidate()

		let itemDescriptions = menu.items.map { item in
			item.isSeparatorItem ? "—" : item.title + (item.isHidden ? " (hidden)" : "") + (item.isEnabled ? "" : " (disabled)")
		}
		try itemDescriptions.joined(separator: "\n").write(to: outputDirectory.appendingPathComponent("\(name)-items.txt"), atomically: true, encoding: .utf8)

		if let image {
			try write(NSBitmapImageRep(cgImage: image), to: "\(name).jpg")
		} else {
			print("Snapshot \(name): the menu could not be captured.")
		}
	}

	/// Returns an image of the menu window that is currently open in this app.
	private func menuWindowImage() -> CGImage? {
		typealias CopyWindowInfo = @convention(c) (UInt32, UInt32) -> Unmanaged<CFArray>?
		typealias CreateImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

		guard let handle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_NOW),
			  let copySymbol = dlsym(handle, "CGWindowListCopyWindowInfo"),
			  let createSymbol = dlsym(handle, "CGWindowListCreateImage") else {
			return nil
		}

		// Option: kCGWindowListOptionOnScreenOnly
		let copyWindowInfo = unsafeBitCast(copySymbol, to: CopyWindowInfo.self)
		guard let windows = copyWindowInfo(1 << 0, 0)?.takeRetainedValue() as? [[String: Any]] else { return nil }

		let processIdentifier = Int(ProcessInfo.processInfo.processIdentifier)
		let menuLevel = Int(CGWindowLevelForKey(.popUpMenuWindow))
		let menuWindow = windows.first { info in
			(info["kCGWindowOwnerPID"] as? NSNumber)?.intValue == processIdentifier && (info["kCGWindowLayer"] as? NSNumber)?.intValue == menuLevel
		}
		guard let windowNumber = (menuWindow?["kCGWindowNumber"] as? NSNumber)?.uint32Value else { return nil }

		// Options: kCGWindowListOptionIncludingWindow, kCGWindowImageBoundsIgnoreFraming | kCGWindowImageBestResolution
		let createImage = unsafeBitCast(createSymbol, to: CreateImage.self)
		return createImage(.null, 1 << 3, windowNumber, 1 << 0 | 1 << 3)?.takeRetainedValue()
	}


	// MARK: - Helpers

	/// Returns the controller of the main window.
	private func mainWindowController() -> MainWindowController? {
		wait(until: { self.findMainWindowController() != nil }, timeout: 5)

		if findMainWindowController() == nil {
			(NSApp.delegate as? AppDelegate)?.showMainWindow()
			wait(for: 1)
		}

		return findMainWindowController()
	}

	private func findMainWindowController() -> MainWindowController? {
		return NSApp.windows.lazy.compactMap { $0.windowController as? MainWindowController }.first
	}

	/// Selects the app of the given bundle in the list.
	private func select(_ bundle: App.Bundle, in listController: UpdateTableViewController) {
		wait(for: 0.5)

		if let app = listController.snapshot.apps.first(where: { $0.identifier == bundle.identifier }), let index = listController.snapshot.index(of: app) {
			listController.selectApp(at: index)
		}
		wait(for: 1.5)
		
		assertVisibleRowsHaveViews(in: listController)
	}

	/// Checks that the list shows a view for every visible row, which fails if animated table updates went wrong.
	private func assertVisibleRowsHaveViews(in listController: UpdateTableViewController, file: StaticString = #filePath, line: UInt = #line) {
		let tableView = listController.tableView!
		let visibleRows = tableView.rows(in: tableView.visibleRect)
		
		for row in visibleRows.lowerBound..<NSMaxRange(visibleRows) {
			XCTAssertNotNil(tableView.view(atColumn: 0, row: row, makeIfNecessary: false), "Row \(row) has no view.", file: file, line: line)
		}
	}
	
	/// Renders the given window in light and dark appearance.
	///
	/// The window is captured from the window server when possible, which includes materials like glass and vibrancy. Otherwise the views are
	/// drawn directly, which can miss content that is only rendered by Core Animation.
	private func render(_ window: NSWindow, named name: String, appearances: [NSAppearance.Name] = [.aqua, .darkAqua]) throws {
		for appearance in appearances {
			window.appearance = NSAppearance(named: appearance)
			wait(for: 0.8)
			
			let suffix = appearance == .darkAqua ? "dark" : "light"
			let baseName = "\(name)-\(suffix)"
			
			// The frame view includes the title bar and toolbar
			let view = try XCTUnwrap(window.contentView?.superview ?? window.contentView)
			view.layoutSubtreeIfNeeded()
			view.display()
			
			if let image = windowServerImage(of: window) {
				try write(NSBitmapImageRep(cgImage: image), to: "\(baseName).jpg")
			} else {
				print("Snapshot \(baseName): the window server image is not available, drawing views instead.")
				
				let representation = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
				view.cacheDisplay(in: view.bounds, to: representation)
				try write(representation, to: "\(baseName).jpg")
				
				if let representation = layerImage(of: view, scale: window.backingScaleFactor) {
					try write(representation, to: "\(baseName)-layer.jpg")
				}
			}
			
			if name == "main" && appearance == .aqua {
				try viewHierarchy(of: view).write(to: outputDirectory.appendingPathComponent("\(baseName)-views.txt"), atomically: true, encoding: .utf8)
			}
		}
		
		window.appearance = nil
	}
	
	/// Writes the given image as JPEG.
	private func write(_ representation: NSBitmapImageRep, to fileName: String) throws {
		let data = try XCTUnwrap(representation.representation(using: .jpeg, properties: [.compressionFactor: 0.85]))
		try data.write(to: outputDirectory.appendingPathComponent(fileName))
	}
	
	/// Returns the window as composited by the window server.
	///
	/// `CGWindowListCreateImage` is unavailable in the current SDK, but still works for windows of the calling app. It is loaded at runtime.
	private func windowServerImage(of window: NSWindow) -> CGImage? {
		typealias CreateImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
		
		// Windows that are not on screen have no window number. Some system windows, like the one of a status item, use numbers outside the range of window IDs.
		guard let windowID = UInt32(exactly: window.windowNumber), windowID > 0,
			  let handle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_NOW),
			  let symbol = dlsym(handle, "CGWindowListCreateImage") else {
			return nil
		}
		
		let createImage = unsafeBitCast(symbol, to: CreateImage.self)
		
		// Options: kCGWindowListOptionIncludingWindow, kCGWindowImageBoundsIgnoreFraming | kCGWindowImageBestResolution
		guard let image = createImage(.null, 1 << 3, windowID, 1 << 0 | 1 << 3)?.takeRetainedValue(),
			  image.width > 1, image.height > 1 else {
			return nil
		}
		
		return image
	}
	
	/// Renders the layer tree of the given view.
	private func layerImage(of view: NSView, scale: CGFloat) -> NSBitmapImageRep? {
		guard let layer = view.layer,
			  let representation = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * scale), pixelsHigh: Int(view.bounds.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
			  let context = NSGraphicsContext(bitmapImageRep: representation) else {
			return nil
		}
		
		representation.size = view.bounds.size
		
		let cgContext = context.cgContext
		cgContext.setFillColor(NSColor.windowBackgroundColor.cgColor)
		cgContext.fill(CGRect(origin: .zero, size: CGSize(width: representation.pixelsWide, height: representation.pixelsHigh)))
		cgContext.scaleBy(x: scale, y: scale)
		layer.render(in: cgContext)
		
		return representation
	}
	
	/// Returns a description of the view hierarchy, to find views that are not rendered.
	private func viewHierarchy(of view: NSView, depth: Int = 0) -> String {
		let indentation = String(repeating: "  ", count: depth)
		var line = "\(indentation)\(type(of: view)) \(NSStringFromRect(view.frame))"
		if view.isHidden { line += " hidden" }
		if view.wantsLayer { line += " layer" }
		if view.alphaValue < 1 { line += " alpha=\(view.alphaValue)" }
		if let textField = view as? NSTextField, !textField.stringValue.isEmpty { line += " \"\(textField.stringValue)\"" }
		
		return ([line] + view.subviews.map { viewHierarchy(of: $0, depth: depth + 1) }).joined(separator: "\n")
	}

	/// Runs the main run loop for the given duration.
	private func wait(for duration: TimeInterval) {
		RunLoop.main.run(until: Date(timeIntervalSinceNow: duration))
	}

	/// Runs the main run loop until the given condition is met or the timeout expires.
	private func wait(until condition: () -> Bool, timeout: TimeInterval) {
		let deadline = Date(timeIntervalSinceNow: timeout)
		while !condition() && Date() < deadline {
			wait(for: 0.1)
		}
	}

}


// MARK: - Sample Data

/// Sample apps shown in the snapshots. System apps are used for their icons.
private struct SampleApps {

	let ready: App.Bundle
	let homebrew: App.Bundle
	let failing: App.Bundle
	let external: App.Bundle
	let updated: App.Bundle
	let upToDate: [App.Bundle]

	/// All sample bundles.
	var bundles: [App.Bundle] {
		[ready, homebrew, failing, external, updated] + upToDate
	}

	/// Updates for the sample bundles.
	let updates: [(App.Bundle, App.Update)]

	init() {
		func bundle(_ name: String, _ version: String, path: String, source: App.Source) -> App.Bundle {
			return App.Bundle(version: Version(versionNumber: version, buildNumber: nil), name: name, bundleIdentifier: "com.example.\(name.replacingOccurrences(of: " ", with: ""))", fileURL: URL(fileURLWithPath: path), source: source)
		}

		ready = bundle("Fathom", "2.7.3", path: "/System/Applications/Maps.app", source: .sparkle)
		homebrew = bundle("Ember Code", "1.94.2", path: "/System/Applications/TextEdit.app", source: .homebrew)
		failing = bundle("Lumen", "5.1", path: "/System/Applications/Photo Booth.app", source: .sparkle)
		external = bundle("Cobalt Chat", "0.42.0", path: "/System/Applications/Messages.app", source: .electron)
		updated = bundle("Harbor", "4.2", path: "/System/Applications/Notes.app", source: .appStore)
		upToDate = [
			bundle("Atlas", "3.4.1", path: "/System/Applications/Calendar.app", source: .appStore),
			bundle("Quill", "12.0", path: "/System/Applications/Preview.app", source: .sparkle),
			bundle("Orbit", "8.3", path: "/System/Applications/Music.app", source: .appStore)
		]

		let releaseNotes = App.Update.ReleaseNotes.html(string: """
			<h3>What’s New</h3>
			<ul>
			<li>Offline maps now download in the background.</li>
			<li>Search results load twice as fast.</li>
			<li>Fixed a crash when opening shared locations.</li>
			</ul>
			""")

		func update(_ bundle: App.Bundle, _ version: String, daysAgo: Double, source: App.Source, external: Bool = false) -> (App.Bundle, App.Update) {
			let action: App.Update.Action = external ? .external(label: bundle.name, block: { _ in }) : .builtIn(block: { _ in })
			let update = App.Update(app: bundle, remoteVersion: Version(versionNumber: version, buildNumber: nil), minimumOSVersion: nil, source: source, date: Date(timeIntervalSinceNow: -daysAgo * 24 * 60 * 60), releaseNotes: releaseNotes, updateAction: action)
			return (bundle, update)
		}

		updates = [
			update(ready, "2.8", daysAgo: 2, source: .sparkle),
			update(homebrew, "1.95.0", daysAgo: 1, source: .homebrew),
			update(failing, "5.2", daysAgo: 4, source: .sparkle),
			update(external, "0.43.1", daysAgo: 3, source: .electron, external: true),
			update(updated, "4.2", daysAgo: 6, source: .appStore)
		]
	}

}

/// An update operation that stays in the given state until it is finished.
private final class SnapshotUpdateOperation: UpdateOperation, @unchecked Sendable {

	/// The state the operation reports.
	private let snapshotState: UpdateOperation.ProgressState

	init(identifier: App.Bundle.Identifier, bundleIdentifier: String, state: UpdateOperation.ProgressState) {
		self.snapshotState = state
		super.init(bundleIdentifier: bundleIdentifier, appIdentifier: identifier)
	}

	override func execute() {
		self.progressState = snapshotState
	}

}
