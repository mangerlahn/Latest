//
//  ViewController.swift
//  Latest
//
//  Created by Max Langer on 15.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Cocoa

/**
 This is the class handling the update process and displaying its results
 */
class UpdateTableViewController: NSViewController, NSMenuItemValidation, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate, Observer {
	
	var id = UUID()
	
    /// The array holding the apps that have an update available.
	var snapshot: AppListSnapshot = AppListSnapshot(withApps: [], filterQuery: nil) {
		didSet {
			self.updatePlaceholderVisibility()
		}
	}
	
	/// Convenience for accessing apps that should be displayed in the table.
	var apps: [AppListSnapshot.Entry] {
		return self.snapshot.entries
	}
	        
    /// The detail view controller that shows the release notes
    weak var releaseNotesViewController : ReleaseNotesViewController?
    
    /// The empty state label centered in the list view indicating that no updates are available
    @IBOutlet weak var placeholderLabel: NSTextField!
	
	/// The label indicating how many updates are available
    @IBOutlet weak var updatesLabel: NSTextField!
        
    /// The menu displayed on secondary clicks on cells in the list
    @IBOutlet weak var tableViewMenu: NSMenu!
    
	/// The currently selected app within the UI.
	var selectedApp: App? {
		willSet {
			if let app = newValue, !self.snapshot.contains(app) {
				fatalError("Attempted to select app that is not available.")
			}
		}
	}

	/// The index of the currently selected app within the UI.
	var selectedAppIndex: Int? {
		if let app = self.selectedApp {
			return self.snapshot.index(of: app)
		}
		
		return nil
	}
	
    
    // MARK: - View Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        self.tableView.rowHeight = AppRowCellView.height
        self.tableViewMenu.delegate = self
        self.tableView.menu = self.tableViewMenu
		
		AppListSettings.shared.add(self, handler: self.updateSnapshot)
        
		UpdateCheckCoordinator.shared.appProvider.addObserver(self) { newValue in
			self.scheduleTableViewUpdate(with: AppListSnapshot(withApps: newValue, filterQuery: self.snapshot.filterQuery), animated: true)
			self.updateTitleAndBatch()
		}
		
		// Move apps between sections when updates start, finish or fail
		self.updateQueueObservation = NotificationCenter.default.addObserver(forName: UpdateQueue.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
			self?.updateQueueDidChange()
		}
		
		// The number of updates is displayed in the window subtitle
		self.updatesLabel.isHidden = true
		
		self.setupFooter()
    }
    
    override func viewWillAppear() {
        super.viewWillAppear()
		
		// Setup title
		self.updateTitleAndBatch()
		
		// Setup search field
        NSLayoutConstraint(item: self.searchField!, attribute: .top, relatedBy: .equal, toItem: self.view.window?.contentLayoutGuide, attribute: .top, multiplier: 1.0, constant: 1).isActive = true
		
		// Start in the list rather than the search field, so the arrow keys move through apps
		self.view.window?.initialFirstResponder = self.tableView
		self.view.window?.makeFirstResponder(self.tableView)
	}
	
	deinit {
		AppListSettings.shared.remove(self)
		UpdateCheckSettings.shared.remove(self)
		self.relativeDateTimer?.invalidate()
		
		[self.updateQueueObservation, self.checkStartObservation, self.checkObservation].compactMap { $0 }.forEach { observation in
			NotificationCenter.default.removeObserver(observation)
		}
	}
    
    
    // MARK: - TableView Stuff
    
    /// The table view displaying the list
    @IBOutlet weak var tableView: NSTableView!
    
	func updateSnapshot() {
		self.scheduleTableViewUpdate(with: self.snapshot.updated(), animated: true)
		self.updateTitleAndBatch()
	}
	
	
    // MARK: Table View Delegate
	
	private func contentCell(for app: App) -> NSView? {
		let cell = tableView.makeView(withIdentifier: AppRowCellView.identifier, owner: self) as? AppRowCellView ?? AppRowCellView()
		
		// Only update image if needed, as this might result in flicker
		let needsIcon = cell.app?.identifier != app.identifier
		cell.configure(with: app, filterQuery: self.snapshot.filterQuery)
		
		if needsIcon {
			cell.imageView?.image = nil
			IconCache.shared.icon(for: app) { [weak cell] image in
				guard let cell, cell.app?.identifier == app.identifier else { return }
				cell.imageView?.image = image
			}
		}

        return cell
	}
	
	private func headerCell(of section: AppListSnapshot.Section) -> NSView? {
		let view = tableView.makeView(withIdentifier: SectionHeaderCellView.identifier, owner: self) as? SectionHeaderCellView ?? SectionHeaderCellView()
		
		view.section = section
		view.toggleHandler = { [weak self] in
			self?.toggleSection(of: section.kind)
		}
		
		return view
	}
	
	/// Collapses or expands the section of the given kind.
	private func toggleSection(of kind: AppListSnapshot.Section.Kind) {
		switch kind {
		case .upToDate:
			AppListSettings.shared.showInstalledUpdates.toggle()
		case .ignored:
			AppListSettings.shared.showIgnoredUpdates.toggle()
		default:
			break
		}
	}
    
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return nil }
		
		switch self.apps[row] {
		case .app(let app):
			return self.contentCell(for: app)
		case .section(let section):
			return self.headerCell(of: section)
		}
    }
    
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return nil }
		
		if let view = tableView.rowView(atRow: row, makeIfNecessary: false) {
			return view
		}
		
		return self.snapshot.isSectionHeader(at: row) ? UpdateGroupRowView() : AppRowView()
    }
    
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return -1 }
		return self.snapshot.isSectionHeader(at: row) ? SectionHeaderCellView.height : AppRowCellView.height
    }
    
    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return false }
        return self.snapshot.isSectionHeader(at: row)
    }
    
    func tableView(_ tableView: NSTableView, rowActionsForRow row: Int, edge: NSTableView.RowActionEdge) -> [NSTableViewRowAction] {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return [] }

		// Prevent section headers from displaying row actions
		if self.snapshot.isSectionHeader(at: row) { return [] }
		
        if edge == .trailing {
			guard let app = self.snapshot.app(at: row) else { return [] }
			
			// Don't provide an update action if the app has no update available
			if !app.updateAvailable || app.isUpdating {
				return []
			}
			
            let action = NSTableViewRowAction(style: .regular, title: updateTitle(for: app), handler: { (action, row) in
                self.updateApp(atIndex: row)
				tableView.rowActionsVisible = false
            })
            
			action.backgroundColor = .systemCyan
            
            return [action]
        } else if edge == .leading {
			let open = NSTableViewRowAction(style: .regular, title: NSLocalizedString("OpenAction", comment: "Action to open a given app.")) { action, row in
				self.openApp(at: row)
				tableView.rowActionsVisible = false
			}
			
            let reveal = NSTableViewRowAction(style: .regular, title: NSLocalizedString("RevealAction", comment: "Revea in Finder Row action"), handler: { (action, row) in
                self.showAppInFinder(at: row)
				tableView.rowActionsVisible = false
            })
			reveal.backgroundColor = .systemGray

            return [open, reveal]
        }
        
        return []
    }
    
    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return false }

        return !self.snapshot.isSectionHeader(at: row)
    }
    
    func tableViewSelectionDidChange(_ notification: Notification) {
        self.selectApp(at: self.tableView.selectedRow)
    }
    
    // MARK: Table View Data Source
    
    func numberOfRows(in tableView: NSTableView) -> Int {
		return self.apps.count
    }
	
	
	// MARK: Update Scheduling
	
	/// The next snapshot to be applied to the table view.
	private var newSnapshot: AppListSnapshot?
	
	/// Whether an table view update is already scheduled.
	private var tableViewUpdateScheduled = false
	
	/// Whether a table view update is currently ongoing.
	private var tableViewUpdateInProgress = false
	
	/// Schedules a table view update with the given snapshot.
	func scheduleTableViewUpdate(with snapshot: AppListSnapshot, animated: Bool) {
		self.newSnapshot = snapshot

		if self.tableViewUpdateInProgress {
			self.tableViewUpdateScheduled = true
			return
		}
				
		if animated {
			if self.tableViewUpdateScheduled {
				return
			}

			self.tableViewUpdateScheduled = true
			self.perform(#selector(updateTableViewAnimated), with: nil, afterDelay: 0.1)
			return
		}
		
		self.tableViewUpdateScheduled = false
		self.newSnapshot = nil
		self.snapshot = snapshot
		self.tableView.reloadData()
		
		// Update selected app
		self.ensureSelection()
	}
	
	@objc func updateTableViewAnimated() {
		guard self.tableViewUpdateScheduled, let snapshot = newSnapshot else {
			return
		}
		self.tableViewUpdateScheduled = false
		self.tableViewUpdateInProgress = true
		
		let oldSnapshot = self.snapshot
		self.snapshot = snapshot
		self.newSnapshot = nil
		self.updateTableView(with: oldSnapshot, with: self.snapshot)
		
		// Update selected app
		self.ensureSelection()
		
		self.tableViewUpdateInProgress = false
		self.updateTableViewAnimated()
	}
    
    
    // MARK: - Public Methods
    
    /// Triggers the update checking mechanism
    func checkForUpdates() {
		// Apps updated before this check are no longer highlighted
		UpdateQueue.shared.clearRecentlyUpdatedApps()
		
		UpdateCheckCoordinator.shared.run()
		self.view.window?.makeFirstResponder(self)
    }

    /**
    Selects the app at the given index.
     - parameter index: The index of the given app. If nil, the currently selected app is deselected.
     */
    func selectApp(at index: Int?) {
        guard let index = index, index >= 0, let app = self.snapshot.app(at: index) else {
			self.selectedApp = nil
            self.tableView.deselectAll(nil)
			self.scrubber?.animator().selectedIndex = -1
			
			// Clear release notes
			if let detailViewController = self.releaseNotesViewController {
				detailViewController.display(releaseNotesFor: nil)
			}
            
            return
        }
        
		if self.selectedApp?.identifier == app.identifier && index == self.tableView.selectedRow {
			// Show changes to the selected app, for example after it has been updated
			if self.selectedApp !== app {
				self.selectedApp = app
				self.releaseNotesViewController?.updateAppInformation(with: app)
			}
			
			return
		}
		
		self.scrubber?.animator().scrollItem(at: index, to: .center)
		self.scrubber?.animator().selectedIndex = index
        
        self.tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        self.tableView.scrollRowToVisible(index)
			
		self.selectedApp = app
		self.releaseNotesViewController?.display(releaseNotesFor: app)
    }
    
    
    // MARK: - Menu Item Stuff
	
	private func rowIndex(forMenuItem menuItem: NSMenuItem?) -> Int {
		guard let app = menuItem?.representedObject as? App, let index = self.snapshot.index(of: app) else { return self.tableView.selectedRow }
		return index
	}
    
    /// Open a single app
    @IBAction func updateApp(_ sender: NSMenuItem?) {
		self.updateApp(atIndex: self.rowIndex(forMenuItem: sender))
    }
	
	@IBAction func ignoreApp(_ sender: NSMenuItem?) {
		self.setIgnored(true, forAppAt: self.rowIndex(forMenuItem: sender))
	}
	
	@IBAction func unignoreApp(_ sender: NSMenuItem?) {
		self.setIgnored(false, forAppAt: self.rowIndex(forMenuItem: sender))
	}
	
	/// Opens the selected app
	@IBAction func openApp(_ sender: NSMenuItem?) {
		self.openApp(at: self.rowIndex(forMenuItem: sender))
	}
    
    /// Show the bundle of an app in Finder
    @IBAction func showAppInFinder(_ sender: NSMenuItem?) {
        self.showAppInFinder(at: self.rowIndex(forMenuItem: sender))
    }
    
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let action = menuItem.action else {
            return true
        }
        
		let index = self.rowIndex(forMenuItem: menuItem)
		guard index >= 0, let app = self.snapshot.app(at: index) else {
			return false
		}
		
		switch action {
		case #selector(updateApp(_:)):
			menuItem.title = updateTitle(for: app)
			return app.updateAvailable && !app.isUpdating
		case #selector(openApp(_:)), #selector(showAppInFinder(_:)):
            return true
		case #selector(ignoreApp(_:)):
			menuItem.isHidden = app.isIgnored
			return true
		case #selector(unignoreApp(_:)):
			menuItem.isHidden = !app.isIgnored
			return true
        default:
            ()
        }
		
		return false
    }
    
    // MARK: Delegate
    
    func menuNeedsUpdate(_ menu: NSMenu) {
        let row = self.tableView.clickedRow
        
        guard row != -1, !self.snapshot.isSectionHeader(at: row) else { return }
		menu.items.forEach({ $0.representedObject = self.snapshot.app(at: row) })
    }
    
	
	// MARK: - Search
	
	/// The search field used for filtering apps
	@IBOutlet weak var searchField: NSSearchField!
	
	
	// MARK: - Actions
	
    /// Updates the app at the given index.
    private func updateApp(atIndex index: Int) {
		guard let app = self.app(at: index) else { return }
		
		// Delay update to improve animations
        DispatchQueue.main.async {
			app.performUpdate()
        }
    }
	
	/// Sets the ignored state for the app at the given index
	private func setIgnored(_ ignored: Bool, forAppAt index: Int) {
		guard let app = self.app(at: index) else { return }
		UpdateCheckCoordinator.shared.appProvider.setIgnoredState(ignored, for: app)
	}
    
	/// Opens the app at a given index.
	private func openApp(at index: Int) {
		self.app(at: index)?.open()
	}
	
    /// Reveals the app at a given index in Finder
    private func showAppInFinder(at index: Int) {
		self.app(at: index)?.showInFinder()
    }
	
	/// Returns the app at the given index, if available.
	private func app(at index: Int) -> App? {
		guard index >= 0 && index < self.apps.count else {
			return nil
		}

		return self.snapshot.app(at: index)
	}
	
	
	// MARK: - Interface Updating
    
    /// Updates the UI depending on available updates (show empty states or update list)
    private func updatePlaceholderVisibility() {
		// Only show placeholder if there are no apps and also no active search (which might produce an empty list)
		let showPlaceholder = self.apps.isEmpty && self.snapshot.filterQuery == nil
		
        if showPlaceholder && self.placeholderLabel.isHidden {
            self.tableView.isHidden = true
            self.placeholderLabel.isHidden = false
        } else if !showPlaceholder && !self.placeholderLabel.isHidden {
            self.tableView.isHidden = false
            self.placeholderLabel.isHidden = true
        }
    }
    
    /// Updates the title in the toolbar ("No / n updates available") and the badge of the app icon
    private func updateTitleAndBatch() {
		let includeLimitedSupport = AppListSettings.shared.includeAppsWithLimitedSupport
		let count = UpdateCheckCoordinator.shared.appProvider.countOfAvailableUpdates(where: { includeLimitedSupport || $0.supportState != .limited })
		
		// Update dock badge
		NSApplication.shared.dockTile.badgeLabel = count == 0 ? nil : NumberFormatter().string(from: count as NSNumber)
		
		self.scrubber?.reloadData()
		self.view.window?.subtitle = self.subtitle(forNumberOfUpdates: count)
    }
	
	/// Returns the window subtitle, describing available updates and when updates were checked last.
	private func subtitle(forNumberOfUpdates count: Int) -> String {
		let numberOfUpdatingApps = UpdateQueue.shared.numberOfUpdatingApps
		if numberOfUpdatingApps > 0 {
			let format = NSLocalizedString("NumberOfAppsUpdating", comment: "Window subtitle while apps are being updated. The placeholder is filled with the number of apps.")
			return String.localizedStringWithFormat(format, numberOfUpdatingApps)
		}
		
		if UpdateCheckCoordinator.shared.isCheckingForUpdates {
			return NSLocalizedString("CheckingForUpdatesStatus", comment: "Window subtitle while updates are being checked.")
		}
		
		let format = NSLocalizedString("NumberOfUpdatesAvailable", comment: "number of updates available")
		var components = [String.localizedStringWithFormat(format, count)]
		
		if let lastCheckDate = UpdateCheckCoordinator.shared.lastCheckDate, !UpdateCheckCoordinator.shared.isCheckingForUpdates {
			let lastCheckFormat = NSLocalizedString("LastCheckDescription", comment: "Part of the window subtitle describing when updates were checked last. The placeholder is filled with a relative date, like '3 minutes ago'.")
			components.append(String(format: lastCheckFormat, self.relativeDateDescription(for: lastCheckDate)))
		}
		
		return components.joined(separator: " · ")
	}
	
	/// Returns a description of the given date relative to now, like "3 minutes ago".
	private func relativeDateDescription(for date: Date) -> String {
		// Avoid describing very recent dates as "in 0 seconds"
		if abs(date.timeIntervalSinceNow) < 60 {
			return NSLocalizedString("JustNowDescription", comment: "Relative description of a date less than a minute ago or from now.")
		}
		
		let formatter = RelativeDateTimeFormatter()
		formatter.unitsStyle = .full
		return formatter.localizedString(for: date, relativeTo: Date())
	}
	
	
	// MARK: - Update Progress
	
	/// Observation of changes to ongoing updates.
	private var updateQueueObservation: NSObjectProtocol?
	
	/// Called whenever the progress of any update changed.
	private func updateQueueDidChange() {
		// Only update the list if apps moved between sections, progress is shown by the rows themselves
		let currentEntries = (self.newSnapshot ?? self.snapshot).entries
		let snapshot = (self.newSnapshot ?? self.snapshot).updated()
		
		guard snapshot.entries != currentEntries else { return }
		
		self.scheduleTableViewUpdate(with: snapshot, animated: true)
		self.updateTitleAndBatch()
	}
	
	
	// MARK: - Footer
	
	/// The label describing automatic update checks.
	private let footerLabel = NSTextField(labelWithString: "")
	
	/// Observation of finished update checks.
	private var checkObservation: NSObjectProtocol?
	
	/// Observation of update checks starting.
	private var checkStartObservation: NSObjectProtocol?
	
	/// Timer updating relative dates.
	private var relativeDateTimer: Timer?
	
	/// Adds a footer below the list, describing when updates are checked automatically.
	private func setupFooter() {
		guard let scrollView = self.tableView.enclosingScrollView else { return }
		
		let footer = NSView()
		footer.translatesAutoresizingMaskIntoConstraints = false
		
		let separator = NSBox()
		separator.boxType = .separator
		separator.translatesAutoresizingMaskIntoConstraints = false
		footer.addSubview(separator)
		
		let icon = NSImageView(image: NSImage(systemSymbolName: "clock", accessibilityDescription: nil)!)
		icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10, weight: .medium)
		icon.contentTintColor = .secondaryLabelColor
		
		self.footerLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
		self.footerLabel.textColor = .secondaryLabelColor
		self.footerLabel.lineBreakMode = .byTruncatingTail
		self.footerLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
		
		let stackView = NSStackView(views: [icon, self.footerLabel])
		stackView.orientation = .horizontal
		stackView.spacing = 5
		stackView.translatesAutoresizingMaskIntoConstraints = false
		footer.addSubview(stackView)
		
		self.view.addSubview(footer)
		
		// Place the list above the footer
		self.view.constraints.filter { constraint in
			(constraint.firstItem === scrollView && constraint.firstAttribute == .bottom) || (constraint.secondItem === scrollView && constraint.secondAttribute == .bottom)
		}.forEach { $0.isActive = false }
		
		NSLayoutConstraint.activate([
			footer.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
			footer.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
			footer.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
			footer.heightAnchor.constraint(equalToConstant: 30),
			scrollView.bottomAnchor.constraint(equalTo: footer.topAnchor),
			
			separator.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
			separator.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
			separator.topAnchor.constraint(equalTo: footer.topAnchor),
			
			stackView.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 16),
			stackView.trailingAnchor.constraint(lessThanOrEqualTo: footer.trailingAnchor, constant: -12),
			stackView.centerYAnchor.constraint(equalTo: footer.centerYAnchor)
		])
		
		// Keep the footer up to date
		UpdateCheckSettings.shared.add(self) { [weak self] in
			// Let the scheduler pick up the new settings first
			DispatchQueue.main.async {
				self?.updateFooter()
			}
		}
		
		self.checkStartObservation = NotificationCenter.default.addObserver(forName: UpdateCheckCoordinator.didStartCheckingNotification, object: nil, queue: .main) { [weak self] _ in
			self?.updateTitleAndBatch()
		}
		
		self.checkObservation = NotificationCenter.default.addObserver(forName: UpdateCheckCoordinator.didFinishCheckingNotification, object: nil, queue: .main) { [weak self] _ in
			self?.updateFooter()
			self?.updateTitleAndBatch()
		}
		
		self.relativeDateTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
			self?.updateFooter()
			self?.updateTitleAndBatch()
		}
		
		self.updateFooter()
	}
	
	/// Updates the description of automatic update checks.
	private func updateFooter() {
		let interval = UpdateCheckSettings.shared.checkInterval
		
		var components = [String]()
		switch interval {
		case .never:
			components.append(NSLocalizedString("AutomaticChecksOffDescription", comment: "Footer of the app list if updates are not checked automatically."))
		case .hourly:
			components.append(NSLocalizedString("HourlyChecksDescription", comment: "Footer of the app list if updates are checked every hour."))
		case .daily:
			components.append(NSLocalizedString("DailyChecksDescription", comment: "Footer of the app list if updates are checked every day."))
		case .weekly:
			components.append(NSLocalizedString("WeeklyChecksDescription", comment: "Footer of the app list if updates are checked every week."))
		}
		
		if interval != .never, let nextCheckDate = ScheduledUpdateChecker.shared.nextCheckDate, nextCheckDate > Date() {
			let format = NSLocalizedString("NextCheckDescription", comment: "Part of the app list footer describing when updates are checked next. The placeholder is filled with a relative date, like 'in 5 hours'.")
			components.append(String(format: format, self.relativeDateDescription(for: nextCheckDate)))
		}
		
		self.footerLabel.stringValue = components.joined(separator: " · ")
	}
	
	private func ensureSelection() {
		self.selectApp(at: self.selectedAppIndex)
	}
	
	/// Animates changes made to the apps list
	private func updateTableView(with oldSnapshot: AppListSnapshot, with newSnapshot: AppListSnapshot) {
		// Entries are matched by identity: the same app, or the same kind of section
		let difference = newSnapshot.entries.difference(from: oldSnapshot.entries) { $0.isSimilar(to: $1) }
		
		var removals = IndexSet()
		var insertions = IndexSet()
		for change in difference {
			switch change {
			case .remove(let offset, _, _):
				removals.insert(offset)
			case .insert(let offset, _, _):
				insertions.insert(offset)
			}
		}
		
		// Apps moving to another section are removed from the old and inserted into the new one
		self.tableView.beginUpdates()
		self.tableView.removeRows(at: removals, withAnimation: [.slideUp, .effectFade])
		self.tableView.insertRows(at: insertions, withAnimation: [.slideDown, .effectFade])
		self.tableView.endUpdates()
		
		// Refresh the remaining rows, as their content may have changed. Only visible rows are reloaded.
		let remainingRows = IndexSet(integersIn: 0..<newSnapshot.entries.count).subtracting(insertions)
		if !remainingRows.isEmpty {
			self.tableView.reloadData(forRowIndexes: remainingRows, columnIndexes: IndexSet(integer: 0))
		}
	}
	
	/// Returns an appropriate title for update actions for the given app.
	private func updateTitle(for app: App) -> String {
		if let externalUpdater = app.externalUpdaterName {
			String(format: NSLocalizedString("ExternalUpdateAction", comment: "Action to update a given app outside of Latest. The placeholder is filled with the name of the external updater. (App Store, App Name)"), externalUpdater)
		} else {
			NSLocalizedString("UpdateAction", comment: "Action to update a given app.")
		}
	}
    
}
