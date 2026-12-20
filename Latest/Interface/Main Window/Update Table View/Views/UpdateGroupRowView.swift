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
		
		// Align the title of the header with the app icons. The inset is applied by constraints within the header, which keep it on the leading side in right-to-left languages.
		for case let header as SectionHeaderCellView in subviews {
			header.contentInset = AppRowView.cellInset
		}
	}
}
