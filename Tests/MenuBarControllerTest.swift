//
//  MenuBarControllerTest.swift
//  LatestTests
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import XCTest
@testable import Latest

final class MenuBarControllerTest: XCTestCase {

	func testMenuEndsWithAppActions() {
		let controller = MenuBarController.shared
		controller.rebuildMenu()

		let items = Array(controller.menu.items.suffix(5))
		XCTAssertEqual(items.map { $0.action.map(NSStringFromSelector) }, ["openLatest:", "checkForUpdates:", "openSettings:", nil, "terminate:"])
		XCTAssertEqual(items.map { $0.keyEquivalent }, ["", "r", ",", "", "q"])
		XCTAssertTrue(items[3].isSeparatorItem)
	}

	func testMenuListsAtMostEightApps() {
		let controller = MenuBarController.shared
		controller.rebuildMenu()

		let appItems = controller.menu.items.filter { $0.representedObject is App }
		XCTAssertLessThanOrEqual(appItems.count, MenuBarController.maximumNumberOfListedApps)
	}

}
