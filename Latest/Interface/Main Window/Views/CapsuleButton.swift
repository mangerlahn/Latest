//
//  CapsuleButton.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Cocoa

/// A compact button drawn as a tinted capsule, used for actions within the app list and for status chips.
class CapsuleButton: NSButton {

	/// The color the button is tinted with.
	var tint: NSColor = .controlAccentColor {
		didSet {
			updateTitle()
		}
	}

	/// Whether the capsule is filled with the tint color, instead of a light tint.
	var isProminent = false {
		didSet {
			updateTitle()
		}
	}

	/// The font used for the title.
	var titleFont: NSFont = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium) {
		didSet {
			updateTitle()
		}
	}

	/// The horizontal padding around the title.
	var horizontalPadding: CGFloat = 10

	/// The height of the capsule.
	var height: CGFloat = 22


	// MARK: - Initialization

	convenience init(text: String, image: NSImage? = nil, target: AnyObject?, action: Selector?) {
		self.init(frame: .zero)

		self.text = text
		self.image = image
		self.target = target
		self.action = action
	}

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		setup()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		setup()
	}

	private func setup() {
		isBordered = false
		bezelStyle = .regularSquare
		imagePosition = .imageLeading
		imageHugsTitle = true
		setButtonType(.momentaryPushIn)
		(cell as? NSButtonCell)?.highlightsBy = []
		focusRingType = .none
		translatesAutoresizingMaskIntoConstraints = false

		setContentHuggingPriority(.required, for: .horizontal)
		setContentCompressionResistancePriority(.required, for: .horizontal)
		updateTitle()
	}


	// MARK: - Appearance

	/// The title of the button.
	var text: String = "" {
		didSet {
			updateTitle()
		}
	}

	/// The color used for the title and image.
	private var foregroundColor: NSColor {
		isProminent ? .white : NSColor.readableTint(for: tint)
	}

	/// Applies the current style to the title.
	private func updateTitle() {
		let paragraphStyle = NSMutableParagraphStyle()
		paragraphStyle.alignment = .center

		attributedTitle = NSAttributedString(string: text, attributes: [
			.font: titleFont,
			.foregroundColor: foregroundColor,
			.paragraphStyle: paragraphStyle
		])
		contentTintColor = foregroundColor

		invalidateIntrinsicContentSize()
		needsDisplay = true
	}

	override var intrinsicContentSize: NSSize {
		var size = super.intrinsicContentSize
		size.width += horizontalPadding * 2
		size.height = height

		return size
	}

	override func draw(_ dirtyRect: NSRect) {
		let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
		let path = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)

		var fillColor = isProminent ? tint : tint.withAlphaComponent(0.14)
		if isHighlighted {
			fillColor = fillColor.blended(withFraction: 0.2, of: .black) ?? fillColor
		}
		if !isEnabled {
			fillColor = fillColor.withAlphaComponent(fillColor.alphaComponent * 0.5)
		}

		fillColor.setFill()
		path.fill()

		super.draw(dirtyRect)
	}

	override func mouseDown(with event: NSEvent) {
		// Buttons without an action are used as plain labels
		guard action != nil else { return }
		super.mouseDown(with: event)
	}

	override func viewDidChangeEffectiveAppearance() {
		super.viewDidChangeEffectiveAppearance()
		updateTitle()
	}

}

extension NSColor {

	/// Returns a version of the given tint color that is readable as text on a light tint of the same color.
	///
	/// Tint colors are slightly darkened in light mode to keep enough contrast against light backgrounds.
	static func readableTint(for color: NSColor) -> NSColor {
		return NSColor(name: nil) { appearance in
			guard appearance.bestMatch(from: [.aqua, .darkAqua]) != .darkAqua else { return color }
			
			var resolvedColor = color
			appearance.performAsCurrentDrawingAppearance {
				resolvedColor = color.blended(withFraction: 0.3, of: .black) ?? color
			}
			
			return resolvedColor
		}
	}

}
