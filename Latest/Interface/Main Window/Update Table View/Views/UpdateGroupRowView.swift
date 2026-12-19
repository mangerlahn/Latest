//
//  UpdateGroupRowView.swift
//  Latest
//
//  Created by Max Langer on 15.08.18.
//  Copyright © 2018 Max Langer. All rights reserved.
//

import Cocoa

/// The row view used by the group rows in the update tableView
class UpdateGroupRowView: NSTableRowView {
	// Prevent any row view drawing
	override func draw(_ dirtyRect: NSRect) {}
	
	override func layout() {
		super.layout()
		
		// Group rows span the entire width, while the cells of app rows are inset. Inset the header the same way, so its title lines up with the app icons.
		let inset = AppRowView.cellInset
		for case let header as SectionHeaderCellView in subviews {
			header.frame = NSRect(x: inset, y: 0, width: max(0, bounds.width - inset * 2), height: bounds.height)
		}
	}
}
