//
//  SettingsFormView.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import AppKit

/// A grouped settings section: a title above a rounded box holding rows, and an optional footnote below.
class SettingsSectionView: NSStackView {

	/// Creates a section with the given title, rows and footnote.
	init(title: String, rows: [SettingsRowView], footnote: String? = nil) {
		super.init(frame: .zero)

		orientation = .vertical
		alignment = .leading
		spacing = 6
		translatesAutoresizingMaskIntoConstraints = false

		let titleField = NSTextField(labelWithString: title)
		titleField.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
		addArrangedSubview(titleField)
		setCustomSpacing(8, after: titleField)

		// Rows, separated by lines
		let box = NSBox()
		box.boxType = .custom
		box.cornerRadius = 8
		box.borderColor = .separatorColor
		box.borderWidth = 1
		box.fillColor = .controlBackgroundColor
		box.titlePosition = .noTitle
		box.contentViewMargins = .zero
		box.translatesAutoresizingMaskIntoConstraints = false

		let rowStack = NSStackView()
		rowStack.orientation = .vertical
		rowStack.alignment = .leading
		rowStack.spacing = 0
		rowStack.translatesAutoresizingMaskIntoConstraints = false

		for (index, row) in rows.enumerated() {
			if index > 0 {
				let separator = NSBox()
				separator.boxType = .separator
				rowStack.addArrangedSubview(separator)
				separator.widthAnchor.constraint(equalTo: rowStack.widthAnchor, constant: -24).isActive = true
				rowStack.setCustomSpacing(0, after: separator)
			}

			rowStack.addArrangedSubview(row)
			row.widthAnchor.constraint(equalTo: rowStack.widthAnchor).isActive = true
		}
		rowStack.alignment = .centerX

		let contentView = NSView()
		contentView.addSubview(rowStack)
		box.contentView = contentView

		NSLayoutConstraint.activate([
			rowStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
			rowStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
			rowStack.topAnchor.constraint(equalTo: contentView.topAnchor),
			rowStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
		])

		addArrangedSubview(box)
		box.widthAnchor.constraint(equalTo: widthAnchor).isActive = true

		if let footnote {
			let footnoteField = SettingsRowView.descriptionField(with: footnote)
			footnoteField.preferredMaxLayoutWidth = 400
			addArrangedSubview(footnoteField)
			footnoteField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12).isActive = true
			footnoteField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12).isActive = true
		}
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

}

/// A row of a settings section, with a title and an optional description on the leading side and a control on the trailing side.
class SettingsRowView: NSView {

	/// The label describing the setting.
	let titleField: NSTextField

	/// The control changing the setting.
	let control: NSView

	/// Whether the setting can be changed. The title of a disabled row is dimmed.
	var isEnabled = true {
		didSet {
			(control as? NSControl)?.isEnabled = isEnabled
			titleField.textColor = isEnabled ? .labelColor : .disabledControlTextColor
		}
	}

	/// Creates a row with the given title, description and control.
	init(title: String, description: String? = nil, control: NSView) {
		self.titleField = NSTextField(wrappingLabelWithString: title)
		self.control = control

		super.init(frame: .zero)
		translatesAutoresizingMaskIntoConstraints = false

		titleField.font = .systemFont(ofSize: NSFont.systemFontSize)
		titleField.isSelectable = false
		titleField.preferredMaxLayoutWidth = 300

		let textStack = NSStackView(views: [titleField])
		textStack.orientation = .vertical
		textStack.alignment = .leading
		textStack.spacing = 2
		textStack.translatesAutoresizingMaskIntoConstraints = false

		if let description {
			textStack.addArrangedSubview(Self.descriptionField(with: description))
		}

		control.translatesAutoresizingMaskIntoConstraints = false
		control.setContentHuggingPriority(.required, for: .horizontal)
		control.setContentCompressionResistancePriority(.required, for: .horizontal)

		addSubview(textStack)
		addSubview(control)

		NSLayoutConstraint.activate([
			textStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
			textStack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
			textStack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -10),
			textStack.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -16),

			control.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
			control.centerYAnchor.constraint(equalTo: centerYAnchor),
			control.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 8),
			control.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -8)
		])

		// Hug the content vertically
		let heightConstraint = heightAnchor.constraint(equalToConstant: 0)
		heightConstraint.priority = .init(1)
		heightConstraint.isActive = true

		// Clicking the title toggles switches
		if control is NSSwitch {
			addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(toggleSwitch(_:))))
		}
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	/// Creates a label for secondary, wrapping text.
	static func descriptionField(with text: String) -> NSTextField {
		let field = NSTextField(wrappingLabelWithString: text)
		field.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
		field.textColor = .secondaryLabelColor
		field.isSelectable = false
		field.preferredMaxLayoutWidth = 300
		field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

		return field
	}

	@objc private func toggleSwitch(_ sender: NSClickGestureRecognizer) {
		guard let toggle = control as? NSSwitch, toggle.isEnabled else { return }

		// Ignore clicks on the switch itself
		let location = sender.location(in: self)
		guard !toggle.frame.contains(location) else { return }

		toggle.state = toggle.state == .on ? .off : .on
		if let action = toggle.action {
			NSApp.sendAction(action, to: toggle.target, from: toggle)
		}
	}

}
