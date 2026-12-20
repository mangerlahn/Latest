//
//  SectionHeaderCellView.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Cocoa

/// The section header of the app list. Sections that can be collapsed show a disclosure button.
class SectionHeaderCellView: NSTableCellView {

	/// The identifier used to reuse headers.
	static let identifier = NSUserInterfaceItemIdentifier("SectionHeaderCellView")

	/// The height of a header.
	static let height: CGFloat = 36

	/// Called when the user collapses or expands the section.
	var toggleHandler: (() -> Void)?

	/// The label holding the sections title.
	private let titleField = NSTextField(labelWithString: "")

	/// The button collapsing and expanding the section.
	private lazy var disclosureButton: NSButton = {
		let button = NSButton(image: NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)!, target: self, action: #selector(toggle(_:)))
		button.isBordered = false
		button.contentTintColor = .tertiaryLabelColor
		button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 9, weight: .bold)

		return button
	}()

	/// The number formatter formatting the app counter.
	private static let numberFormatter = NumberFormatter()

	/// The horizontal inset of the header's contents.
	///
	/// Group rows span the entire width of the list, while the cells of app rows are inset. Headers use the same inset, so their title lines up with the app icons.
	var contentInset: CGFloat = 0 {
		didSet {
			guard contentInset != oldValue else { return }
			updateInsetConstraints()
		}
	}

	private var leadingConstraint: NSLayoutConstraint!
	private var trailingConstraint: NSLayoutConstraint!


	// MARK: - Initialization

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		setup()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		setup()
	}

	private func setup() {
		identifier = Self.identifier

		titleField.lineBreakMode = .byTruncatingTail
		titleField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

		let stackView = NSStackView(views: [titleField, disclosureButton])
		stackView.orientation = .horizontal
		stackView.alignment = .centerY
		stackView.spacing = 4
		stackView.translatesAutoresizingMaskIntoConstraints = false
		addSubview(stackView)

		leadingConstraint = stackView.leadingAnchor.constraint(equalTo: leadingAnchor)
		trailingConstraint = stackView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor)
		updateInsetConstraints()

		NSLayoutConstraint.activate([
			leadingConstraint,
			trailingConstraint,
			stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
		])

		// The entire header toggles collapsible sections
		addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(headerClicked(_:))))
	}


	private func updateInsetConstraints() {
		leadingConstraint.constant = contentInset + 4
		trailingConstraint.constant = -(contentInset + 6)
	}


	// MARK: - Content

	/// The section to be presented by this view.
	var section: AppListSnapshot.Section? {
		didSet {
			guard let section else { return }

			titleField.attributedStringValue = Self.title(for: section)

			disclosureButton.isHidden = !section.kind.isCollapsible
			disclosureButton.image = NSImage(systemSymbolName: section.isCollapsed ? "chevron.right" : "chevron.down", accessibilityDescription: nil)
			disclosureButton.setAccessibilityLabel(section.isCollapsed ? NSLocalizedString("ExpandSectionAction", comment: "Accessibility label of the button that shows the apps of a section in the app list.") : NSLocalizedString("CollapseSectionAction", comment: "Accessibility label of the button that hides the apps of a section in the app list."))
		}
	}

	/// Returns the formatted title of the given section, including the number of apps.
	private static func title(for section: AppListSnapshot.Section) -> NSAttributedString {
		let count = numberFormatter.string(from: section.numberOfApps as NSNumber) ?? "0"
		let format = NSLocalizedString("SectionTitle", comment: "The title of a section divider in the app list. The first placeholder is the name of the section. The value in paranthesis describes how many apps are in that section, number of apps is inserted in the second placeholder. Use the HTML underline tag <u> to mark the deemphasized part of the text, which should be the count. Example: 'Installed Apps (42)'")
		var text = String(format: format, section.title, count)

		// Find the deemphasized part, marked by the underline tag
		var deemphasizedRange: NSRange?
		if let start = text.range(of: "<u>"), let end = text.range(of: "</u>", range: start.upperBound..<text.endIndex) {
			let deemphasizedText = String(text[start.upperBound..<end.lowerBound])
			let location = NSRange(text.startIndex..<start.lowerBound, in: text).length
			text.replaceSubrange(start.lowerBound..<end.upperBound, with: deemphasizedText)
			deemphasizedRange = NSRange(location: location, length: (deemphasizedText as NSString).length)
		}

		let title = NSMutableAttributedString(string: text, attributes: [
			.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold),
			.foregroundColor: NSColor.secondaryLabelColor
		])

		if let deemphasizedRange {
			title.addAttributes([
				.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular),
				.foregroundColor: NSColor.tertiaryLabelColor
			], range: deemphasizedRange)
		}

		return title
	}


	// MARK: - Actions

	@objc private func headerClicked(_ sender: NSClickGestureRecognizer) {
		// The disclosure button handles clicks itself
		guard !disclosureButton.bounds.contains(sender.location(in: disclosureButton)) else { return }
		toggle(sender)
	}
	
	@objc private func toggle(_ sender: Any?) {
		guard section?.kind.isCollapsible ?? false else { return }
		toggleHandler?()
	}

}
