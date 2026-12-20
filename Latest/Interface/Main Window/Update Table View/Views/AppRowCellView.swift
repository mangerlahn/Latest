//
//  AppRowCellView.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Cocoa

/// A row of the app list, showing an app with its version information, the progress of an ongoing update and an action to update the app.
class AppRowCellView: NSTableCellView {

	/// The identifier used to reuse rows.
	static let identifier = NSUserInterfaceItemIdentifier("AppRowCellView")

	/// The height of a row.
	static let height: CGFloat = 54

	/// The visual states a row can be in.
	private enum Style {
		/// The app is up to date, or no action is available.
		case plain

		/// An update can be installed from within Latest.
		case ready

		/// An update is installed outside of Latest.
		case external

		/// The app is currently being updated.
		case updating(UpdateOperation.ProgressState)

		/// The last update of the app failed.
		case failed(Error)

		/// The app has just been updated.
		case updated
	}


	// MARK: - Views

	/// The icon of the app.
	private let iconView = NSImageView()

	/// The name of the app.
	private let nameField = NSTextField(labelWithString: "")

	/// Version information, update progress or errors.
	private let detailField = NSTextField(labelWithString: "")

	/// The progress of an ongoing update.
	private let progressIndicator = NSProgressIndicator()
	
	/// The stack holding the name, details and progress.
	private lazy var textStack = NSStackView(views: [nameField, detailField])

	/// The button to update or open the app.
	private lazy var actionButton: CapsuleButton = {
		let button = CapsuleButton(text: "", target: self, action: #selector(performAction(_:)))

		// Row actions stay neutral, the accent is reserved for Update All
		button.tint = .labelColor

		return button
	}()

	/// The button to stop an ongoing update.
	private lazy var stopButton: NSButton = {
		let image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: NSLocalizedString("StopUpdateAction", comment: "Action to stop an ongoing update."))!
		let button = NSButton(image: image, target: self, action: #selector(cancelUpdate(_:)))
		button.isBordered = false
		button.contentTintColor = .tertiaryLabelColor
		button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
		button.toolTip = NSLocalizedString("StopUpdateAction", comment: "Action to stop an ongoing update.")

		return button
	}()

	/// Indicates that the app has just been updated.
	private let checkmarkView: NSImageView = {
		let image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)!
		let imageView = NSImageView(image: image)
		imageView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
		imageView.contentTintColor = .systemGreen

		return imageView
	}()


	// MARK: - Initialization

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		setup()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		setup()
	}

	deinit {
		if let app {
			UpdateQueue.shared.removeObserver(self, for: app.identifier)
		}
	}

	private func setup() {
		identifier = Self.identifier
		imageView = iconView
		textField = nameField

		iconView.imageScaling = .scaleProportionallyUpOrDown

		nameField.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .medium)
		nameField.lineBreakMode = .byTruncatingTail
		nameField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

		detailField.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
		detailField.textColor = .secondaryLabelColor
		detailField.lineBreakMode = .byTruncatingTail
		detailField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

		// The details combine version numbers with the name of the source. Follow the direction of the interface, rather than the one of the first word.
		detailField.baseWritingDirection = NSApp.userInterfaceLayoutDirection == .rightToLeft ? .rightToLeft : .leftToRight

		progressIndicator.style = .bar
		progressIndicator.controlSize = .small
		progressIndicator.minValue = 0
		progressIndicator.maxValue = 1

		textStack.orientation = .vertical
		textStack.alignment = .leading
		textStack.spacing = 2
		textStack.translatesAutoresizingMaskIntoConstraints = false
		
		let accessoryStack = NSStackView(views: [actionButton, stopButton, checkmarkView])
		accessoryStack.orientation = .horizontal
		accessoryStack.spacing = 6
		
		// Buttons stay at the trailing edge, the text takes the remaining space
		accessoryStack.setHuggingPriority(.required, for: .horizontal)
		accessoryStack.setContentHuggingPriority(.required, for: .horizontal)
		textStack.setHuggingPriority(.init(1), for: .horizontal)
		accessoryStack.translatesAutoresizingMaskIntoConstraints = false
		
		iconView.translatesAutoresizingMaskIntoConstraints = false
		
		addSubview(iconView)
		addSubview(textStack)
		addSubview(accessoryStack)
		
		NSLayoutConstraint.activate([
			iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
			iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
			iconView.widthAnchor.constraint(equalToConstant: 34),
			iconView.heightAnchor.constraint(equalToConstant: 34),
			
			textStack.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
			textStack.trailingAnchor.constraint(equalTo: accessoryStack.leadingAnchor, constant: -8),
			textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
			
			accessoryStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
			accessoryStack.centerYAnchor.constraint(equalTo: centerYAnchor)
		])
		
		apply(.plain)
	}


	// MARK: - Content

	/// The app represented by this row.
	private(set) var app: App?

	/// The current search query, highlighted in the name of the app.
	private var filterQuery: String?

	/// The current visual state of the row.
	private var style = Style.plain

	/// Displays the given app.
	func configure(with app: App, filterQuery: String?) {
		if let oldApp = self.app {
			UpdateQueue.shared.removeObserver(self, for: oldApp.identifier)
		}

		self.app = app
		self.filterQuery = filterQuery
		updateName()

		// The handler is called immediately with the current state
		UpdateQueue.shared.addObserver(self, to: app.identifier) { [weak self] state in
			self?.updateStyle(with: state)
		}
	}

	/// Determines the style of the row from the given update state.
	private func updateStyle(with state: UpdateOperation.ProgressState) {
		guard let app else { return }

		if state.isInProgress {
			apply(.updating(state))
			return
		}

		switch AppListSnapshot.Section.Kind(of: app) {
		case .failed:
			if case .error(let error) = state {
				apply(.failed(error))
			} else if let error = UpdateQueue.shared.failure(for: app.identifier) {
				apply(.failed(error))
			} else {
				apply(.ready)
			}
		case .ready:
			apply(.ready)
		case .external:
			apply(.external)
		case .recentlyUpdated:
			apply(.updated)
		case .updating, .upToDate, .ignored:
			apply(.plain)
		}
	}

	/// Updates the contents of the row to match the given style.
	private func apply(_ style: Style) {
		self.style = style

		var detail = versionDescription
		var detailColor = NSColor.secondaryLabelColor
		var actionTitle: String?
		var isUpdating = false

		actionButton.toolTip = nil

		switch style {
		case .plain:
			break
		case .ready:
			actionTitle = NSLocalizedString("UpdateAction", comment: "Action to update a given app.")
		case .external:
			if app?.source == .appStore {
				actionTitle = NSLocalizedString("OpenAppStoreAction", comment: "Short action in the app list to update an app in the App Store, by opening its page there.")
			} else {
				actionTitle = NSLocalizedString("OpenAction", comment: "Action to open a given app.")
			}
			if let name = app?.externalUpdaterName {
				actionButton.toolTip = String(format: NSLocalizedString("ExternalUpdateAction", comment: "Action to update a given app outside of Latest. The placeholder is filled with the name of the external updater. (App Store, App Name)"), name)
			}
		case .updating(let state):
			isUpdating = true
			detail = progressDescription(for: state)

			if let fraction = state.fractionCompleted {
				progressIndicator.stopAnimation(nil)
				progressIndicator.isIndeterminate = false
				progressIndicator.doubleValue = fraction
			} else {
				progressIndicator.isIndeterminate = true
				progressIndicator.startAnimation(nil)
			}

			if case .cancelling = state {
				stopButton.isEnabled = false
			} else {
				stopButton.isEnabled = true
			}
		case .failed(let error):
			detail = error.localizedDescription
			detailColor = .systemRed
			actionTitle = NSLocalizedString("RetryAction", comment: "Button to retry an update in an error dialogue")
		case .updated:
			let version = app?.localizedVersionInformation.map { $0.newVersion ?? $0.currentVersion } ?? ""
			detail = String(format: NSLocalizedString("UpdatedToVersionStatus", comment: "Status of an app that has just been updated. The placeholder is filled with the new version number, e.g. 'Updated to 2.8'"), version)
		}

		detailField.stringValue = detail
		detailField.textColor = detailColor
		detailField.toolTip = detail

		setProgressVisible(isUpdating)
		if !isUpdating {
			progressIndicator.stopAnimation(nil)
		}
		stopButton.isHidden = !isUpdating

		actionButton.isHidden = actionTitle == nil
		actionButton.text = actionTitle ?? ""

		if case .updated = style {
			checkmarkView.isHidden = false
		} else {
			checkmarkView.isHidden = true
		}
	}

	/// Shows or hides the progress bar below the details.
	private func setProgressVisible(_ visible: Bool) {
		if visible && progressIndicator.superview == nil {
			textStack.addArrangedSubview(progressIndicator)
			progressIndicator.widthAnchor.constraint(equalTo: textStack.widthAnchor).isActive = true
		} else if !visible && progressIndicator.superview != nil {
			textStack.removeArrangedSubview(progressIndicator)
			progressIndicator.removeFromSuperview()
		}
	}
	
	/// Describes the version of the app, including the new version and source of the update, if available.
	private var versionDescription: String {
		guard let app else { return "" }
		var components = [String]()

		if let versionInformation = app.localizedVersionInformation {
			if app.updateAvailable, let newVersion = versionInformation.newVersion {
				components.append(String(format: NSLocalizedString("VersionTransitionFormat", comment: "Short description of an available update, showing the installed and the new version, e.g. '2.7.3 → 2.8'. The first placeholder is the installed version, the second one the new version."), versionInformation.currentVersion, newVersion))
			} else {
				components.append(versionInformation.currentVersion)
			}
		}

		if let sourceName = app.source.sourceName {
			components.append(sourceName)
		}

		return components.joined(separator: " · ")
	}

	/// Describes the given update progress.
	private func progressDescription(for state: UpdateOperation.ProgressState) -> String {
		if app?.source == .homebrew, case .installing = state {
			return NSLocalizedString("UpgradingWithHomebrewStatus", comment: "Update progress state while Homebrew updates an app.")
		}

		return state.localizedDescription ?? ""
	}

	/// Updates the name of the app, highlighting the search query.
	private func updateName() {
		guard let app else { return }

		let name = NSMutableAttributedString(attributedString: app.highlightedName(for: filterQuery))
		name.addAttribute(.font, value: nameField.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize), range: NSRange(location: 0, length: name.length))
		nameField.attributedStringValue = name
	}


	// MARK: - Actions

	@objc private func performAction(_ sender: Any?) {
		guard let app else { return }

		switch style {
		case .ready, .external, .failed:
			guard app.updateAvailable, !app.isUpdating else { return }
			app.performUpdate()
		default:
			break
		}
	}

	@objc private func cancelUpdate(_ sender: Any?) {
		app?.cancelUpdate()
	}


	// MARK: - Accessibility

	override func accessibilityLabel() -> String? {
		guard let app else { return nil }
		return [app.name, detailField.stringValue].filter { !$0.isEmpty }.joined(separator: ", ")
	}

}

/// The row view of apps in the list.
///
/// Selected rows are always drawn with a subtle highlight, which keeps the buttons of the row readable.
class AppRowView: NSTableRowView {

	override var isEmphasized: Bool {
		get { false }
		set {}
	}
	
	/// The horizontal inset of the cells within app rows, which section headers align to.
	private(set) static var cellInset: CGFloat = 16
	
	override func layout() {
		super.layout()
		
		guard let cell = subviews.first(where: { $0 is AppRowCellView }), cell.frame.width > 0, cell.frame.minX != Self.cellInset else { return }
		Self.cellInset = cell.frame.minX
		
		// Realign the section headers
		(superview as? NSTableView)?.enumerateAvailableRowViews { rowView, _ in
			if rowView is UpdateGroupRowView {
				rowView.needsLayout = true
			}
		}
	}

}
