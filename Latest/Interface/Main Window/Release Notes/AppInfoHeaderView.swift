//
//  AppInfoHeaderView.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Cocoa

/// The header of the detail view, showing information about the selected app, actions and the progress of an ongoing update.
class AppInfoHeaderView: NSView {

	/// Called when the user asks for details about the support state of the app. The given view is the anchor of the request.
	var supportInfoHandler: ((NSView) -> Void)?


	// MARK: - Views

	private let iconView = NSImageView()

	private let nameField = NSTextField(labelWithString: "")

	private let versionField = NSTextField(wrappingLabelWithString: "")

	/// The release date and source of the update.
	private let metaField = NSTextField(labelWithString: "")

	private lazy var supportChip = CapsuleButton(text: "", target: self, action: #selector(showSupportInfo(_:)))

	private lazy var updateButton = Self.button(target: self, action: #selector(update(_:)))

	private lazy var openButton = Self.button(title: NSLocalizedString("OpenAction", comment: "Action to open a given app."), target: self, action: #selector(openApp(_:)))

	private lazy var ignoreButton = Self.button(target: self, action: #selector(toggleIgnored(_:)))

	private lazy var progressCard = UpdateProgressCard(target: self)

	private lazy var buttonStack = NSStackView(views: [updateButton, openButton, ignoreButton])
	
	private let infoStack = NSStackView()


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
		translatesAutoresizingMaskIntoConstraints = false

		iconView.imageScaling = .scaleProportionallyUpOrDown

		nameField.font = .systemFont(ofSize: 24, weight: .semibold)
		nameField.lineBreakMode = .byTruncatingTail
		nameField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
		nameField.isSelectable = true

		versionField.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
		versionField.textColor = .secondaryLabelColor
		versionField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

		metaField.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
		metaField.textColor = .secondaryLabelColor
		metaField.lineBreakMode = .byTruncatingTail
		metaField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

		// The support chip is the only control among the details. Only its status dot carries color.
		supportChip.titleFont = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
		supportChip.tint = .secondaryLabelColor
		supportChip.horizontalPadding = 8
		supportChip.toolTip = NSLocalizedString("SupportStateInfoToolTip", comment: "Tool tip of the button showing how well Latest supports updating an app.")

		let metaStack = NSStackView(views: [metaField, supportChip])
		metaStack.orientation = .horizontal
		metaStack.alignment = .centerY
		metaStack.spacing = 8

		buttonStack.orientation = .horizontal
		buttonStack.spacing = 8

		let titleStack = NSStackView(views: [nameField, versionField])
		titleStack.orientation = .vertical
		titleStack.alignment = .leading
		titleStack.spacing = 2

		infoStack.addArrangedSubview(titleStack)
		infoStack.addArrangedSubview(metaStack)
		infoStack.addArrangedSubview(buttonStack)
		infoStack.orientation = .vertical
		infoStack.alignment = .leading
		infoStack.spacing = 12
		infoStack.setCustomSpacing(8, after: titleStack)
		infoStack.translatesAutoresizingMaskIntoConstraints = false
		
		iconView.translatesAutoresizingMaskIntoConstraints = false
		addSubview(iconView)
		addSubview(infoStack)
		
		NSLayoutConstraint.activate([
			iconView.leadingAnchor.constraint(equalTo: leadingAnchor),
			iconView.topAnchor.constraint(equalTo: topAnchor),
			iconView.widthAnchor.constraint(equalToConstant: 80),
			iconView.heightAnchor.constraint(equalToConstant: 80),
			bottomAnchor.constraint(greaterThanOrEqualTo: iconView.bottomAnchor),
			
			infoStack.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 16),
			infoStack.trailingAnchor.constraint(equalTo: trailingAnchor),
			infoStack.topAnchor.constraint(equalTo: topAnchor),
			bottomAnchor.constraint(greaterThanOrEqualTo: infoStack.bottomAnchor),
			
			titleStack.widthAnchor.constraint(equalTo: infoStack.widthAnchor)
		])
		
		// Hug the content vertically
		let heightConstraint = heightAnchor.constraint(equalToConstant: 0)
		heightConstraint.priority = .init(1)
		heightConstraint.isActive = true
	}
	
	/// Shows or hides the card with update progress below the actions.
	private func setProgressCardVisible(_ visible: Bool) {
		if visible && progressCard.superview == nil {
			infoStack.addArrangedSubview(progressCard)
			progressCard.widthAnchor.constraint(equalTo: infoStack.widthAnchor).isActive = true
		} else if !visible && progressCard.superview != nil {
			infoStack.removeArrangedSubview(progressCard)
			progressCard.removeFromSuperview()
		}
	}
	
	/// Creates a large push button.
	private static func button(title: String = "", target: AnyObject, action: Selector) -> NSButton {
		let button = NSButton(title: title, target: target, action: action)
		button.bezelStyle = .rounded
		button.controlSize = .large

		return button
	}


	// MARK: - Content

	/// The app presented by the header.
	private(set) var app: App?

	/// The current update state of the app.
	private var state = UpdateOperation.ProgressState.none

	/// Date formatter used to display the release date of an update.
	private static let dateFormatter: DateFormatter = {
		let dateFormatter = DateFormatter()
		dateFormatter.dateStyle = .medium
		dateFormatter.timeStyle = .none

		return dateFormatter
	}()

	/// Displays the given app.
	func display(_ app: App) {
		let isNewApp = self.app?.identifier != app.identifier

		if let oldApp = self.app, isNewApp {
			UpdateQueue.shared.removeObserver(self, for: oldApp.identifier)
		}
		self.app = app

		nameField.stringValue = app.name
		versionField.stringValue = Self.versionDescription(for: app)

		// Icon
		if isNewApp {
			iconView.image = nil
		}
		IconCache.shared.icon(for: app) { [weak self] image in
			guard self?.app?.identifier == app.identifier else { return }
			self?.iconView.image = image
		}

		// Release date and source
		var metaComponents = [String]()
		if let date = app.latestUpdateDate {
			metaComponents.append(String(format: NSLocalizedString("ReleaseDateDescription", comment: "Describes when an update was released. The placeholder is filled with the date, e.g. 'Released Dec 12, 2026'"), Self.dateFormatter.string(from: date)))
		}
		if let sourceName = app.source.sourceName {
			metaComponents.append(sourceName)
		}
		metaField.stringValue = metaComponents.joined(separator: " · ")
		metaField.isHidden = metaComponents.isEmpty

		// Support state
		supportChip.text = app.supportState.label
		supportChip.image = Self.chipImage(app.supportState.statusImage)

		// Ignoring
		ignoreButton.title = app.isIgnored ? NSLocalizedString("UnignoreAppAction", comment: "Action to show updates of an app again, after it was ignored.") : NSLocalizedString("IgnoreAppAction", comment: "Action to ignore updates of an app.")

		// Update progress, the handler is called immediately with the current state
		if isNewApp {
			UpdateQueue.shared.addObserver(self, to: app.identifier) { [weak self] state in
				self?.update(with: state)
			}
		} else {
			update(with: UpdateQueue.shared.state(for: app.identifier))
		}
	}

	/// Updates the actions and progress for the given update state.
	private func update(with state: UpdateOperation.ProgressState) {
		guard let app else { return }
		self.state = state

		// A failed update is retried from the error card, like an ongoing update is stopped from the progress card
		let showsError: Bool
		if case .error = state, app.updateAvailable {
			showsError = true
		} else {
			showsError = false
		}

		// Update action
		let canUpdate = app.updateAvailable && !state.isInProgress
		if canUpdate, let externalUpdaterName = app.externalUpdaterName {
			updateButton.title = String(format: NSLocalizedString("ExternalUpdateAction", comment: "Action to update a given app outside of Latest. The placeholder is filled with the name of the external updater. (App Store, App Name)"), externalUpdaterName)
		} else if canUpdate, let newVersion = app.localizedVersionInformation?.newVersion {
			updateButton.title = String(format: NSLocalizedString("UpdateToVersionAction", comment: "Action to update an app to the given version, e.g. 'Update to 2.8'"), newVersion)
		} else {
			updateButton.title = NSLocalizedString("UpdateAction", comment: "Action to update a given app.")
		}
		updateButton.isHidden = !canUpdate || showsError

		ignoreButton.isHidden = !(app.updateAvailable || app.isIgnored)

		// Progress and errors
		if state.isInProgress {
			progressCard.showProgress(state, isHomebrewUpdate: app.source == .homebrew)
			setProgressCardVisible(true)
		} else if case .error(let error) = state, app.updateAvailable {
			progressCard.showError(error)
			setProgressCardVisible(true)
		} else {
			setProgressCardVisible(false)
		}
	}

	/// Returns a sentence describing the installed and available version of the given app.
	private static func versionDescription(for app: App) -> String {
		guard let versionInformation = app.localizedVersionInformation else { return "" }

		if app.updateAvailable, let newVersion = versionInformation.newVersion {
			return String(format: NSLocalizedString("NewVersionAvailableDescription", comment: "Describes an available update. The first placeholder is the new version, the second one the installed version, e.g. 'Version 2.8 is available. You have 2.7.3.'"), newVersion, versionInformation.currentVersion)
		}

		if app.remoteVersion != nil {
			return String(format: NSLocalizedString("LatestVersionInstalledDescription", comment: "Describes that the latest version of an app is installed. The placeholder is filled with the version, e.g. 'You have the latest version, 2.8.'"), versionInformation.currentVersion)
		}

		return versionInformation.combined(includeNew: false)
	}

	/// Returns a small copy of the given image for use in chips.
	private static func chipImage(_ image: NSImage?) -> NSImage? {
		guard let image = image?.copy() as? NSImage else { return nil }
		image.size = NSSize(width: 12, height: 12)

		return image
	}


	// MARK: - Actions

	@objc private func update(_ sender: Any?) {
		guard let app, app.updateAvailable, !app.isUpdating else { return }
		app.performUpdate()
	}

	@objc fileprivate func cancelUpdate(_ sender: Any?) {
		app?.cancelUpdate()
	}

	@objc fileprivate func retryUpdate(_ sender: Any?) {
		update(sender)
	}

	@objc private func openApp(_ sender: Any?) {
		app?.open()
	}

	@objc private func toggleIgnored(_ sender: Any?) {
		guard let app else { return }
		UpdateCheckCoordinator.shared.appProvider.setIgnoredState(!app.isIgnored, for: app)
	}

	@objc private func showSupportInfo(_ sender: NSView) {
		supportInfoHandler?(sender)
	}

}


// MARK: - Progress Card

/// A card showing the progress of an ongoing update, or the error of a failed update.
private class UpdateProgressCard: NSBox {

	private let titleField = NSTextField(labelWithString: "")

	private let detailField = NSTextField(wrappingLabelWithString: "")

	private let progressIndicator = NSProgressIndicator()

	private let actionButton: NSButton

	/// The header handling the actions of the card.
	private weak var header: AppInfoHeaderView?

	init(target: AppInfoHeaderView) {
		self.header = target
		self.actionButton = NSButton(title: "", target: nil, action: nil)

		super.init(frame: .zero)

		boxType = .custom
		borderWidth = 0
		cornerRadius = 10
		fillColor = .quaternaryLabelColor
		titlePosition = .noTitle
		contentViewMargins = NSSize(width: 16, height: 12)
		translatesAutoresizingMaskIntoConstraints = false

		titleField.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)

		detailField.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
		detailField.textColor = .secondaryLabelColor
		detailField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

		progressIndicator.style = .bar
		progressIndicator.minValue = 0
		progressIndicator.maxValue = 1

		actionButton.bezelStyle = .rounded
		actionButton.controlSize = .small
		actionButton.target = self
		actionButton.action = #selector(performAction(_:))

		let titleStack = NSStackView(views: [titleField, NSView(), actionButton])
		titleStack.orientation = .horizontal
		titleStack.alignment = .centerY

		let stackView = NSStackView(views: [titleStack, detailField, progressIndicator])
		stackView.orientation = .vertical
		stackView.alignment = .leading
		stackView.spacing = 6
		stackView.translatesAutoresizingMaskIntoConstraints = false

		let contentView = NSView()
		contentView.addSubview(stackView)
		self.contentView = contentView

		NSLayoutConstraint.activate([
			stackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
			stackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
			stackView.topAnchor.constraint(equalTo: contentView.topAnchor),
			stackView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

			titleStack.widthAnchor.constraint(equalTo: stackView.widthAnchor),
			detailField.widthAnchor.constraint(equalTo: stackView.widthAnchor),
			progressIndicator.widthAnchor.constraint(equalTo: stackView.widthAnchor)
		])
	}

	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	/// Whether the card shows an error.
	private var showsError = false

	/// Shows the given update progress.
	func showProgress(_ state: UpdateOperation.ProgressState, isHomebrewUpdate: Bool) {
		showsError = false

		if isHomebrewUpdate, case .installing = state {
			titleField.stringValue = NSLocalizedString("UpgradingWithHomebrewStatus", comment: "Update progress state while Homebrew updates an app.")
			detailField.stringValue = ""
		} else {
			titleField.stringValue = state.localizedTitle ?? ""
			detailField.stringValue = state.localizedProgressDetail ?? ""
		}
		titleField.textColor = .labelColor
		detailField.isHidden = detailField.stringValue.isEmpty

		progressIndicator.isHidden = false
		if let fraction = state.fractionCompleted {
			progressIndicator.stopAnimation(nil)
			progressIndicator.isIndeterminate = false
			progressIndicator.doubleValue = fraction
		} else {
			progressIndicator.isIndeterminate = true
			progressIndicator.startAnimation(nil)
		}

		actionButton.title = NSLocalizedString("StopUpdateAction", comment: "Action to stop an ongoing update.")
		if case .cancelling = state {
			actionButton.isEnabled = false
		} else {
			actionButton.isEnabled = true
		}
	}

	/// Shows the given error.
	func showError(_ error: Error) {
		showsError = true

		titleField.stringValue = NSLocalizedString("UpdateFailedTitle", comment: "Title shown when updating an app failed.")
		titleField.textColor = .systemRed
		detailField.stringValue = error.localizedDescription
		detailField.isHidden = false

		progressIndicator.stopAnimation(nil)
		progressIndicator.isHidden = true

		actionButton.title = NSLocalizedString("RetryAction", comment: "Button to retry an update in an error dialogue")
		actionButton.isEnabled = true
	}

	@objc private func performAction(_ sender: Any?) {
		if showsError {
			header?.retryUpdate(sender)
		} else {
			header?.cancelUpdate(sender)
		}
	}

}
