//
//  MainWindowController.swift
//  Latest
//
//  Created by Max Langer on 27.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Cocoa

/**
 This class controls the main window of the app. It includes the list of apps that have an update available as well as the release notes for the specific update.
 */
class MainWindowController: NSWindowController, NSMenuItemValidation, NSMenuDelegate, UpdateCheckProgressReporting {
    
	/// Encapsulates the main window items with their according tag identifiers
	private enum MainMenuItem: Int {
		case latest = 0, file, edit, view, window, help
	}
    
    /// The list view holding the apps
    lazy var listViewController : UpdateTableViewController = {
		let splitViewController = self.contentViewController as? NSSplitViewController
        guard let firstItem = splitViewController?.splitViewItems[0], let controller = firstItem.viewController as? UpdateTableViewController else {
                return UpdateTableViewController()
        }
		
		// Override sidebar collapsing behavior
		firstItem.canCollapse = false
        
        return controller
    }()
    
    /// The detail view controller holding the release notes
    lazy var releaseNotesViewController : ReleaseNotesViewController = {
        guard let splitViewController = self.contentViewController as? NSSplitViewController,
            let secondItem = splitViewController.splitViewItems[1].viewController as? ReleaseNotesViewController else {
                return ReleaseNotesViewController()
        }
        
        return secondItem
    }()
    
    /// The progress indicator showing how many apps have been checked for updates
    private let progressIndicator: NSProgressIndicator = {
		let progressIndicator = NSProgressIndicator()
		progressIndicator.style = .spinning
		progressIndicator.controlSize = .small
		progressIndicator.isDisplayedWhenStopped = false
		
		return progressIndicator
	}()
    
    /// The toolbar item that triggers an reload/recheck for updates
    private var reloadItem: NSToolbarItem?
	
	/// The touch bar button that triggers an reload/recheck for updates
    @IBOutlet weak var reloadTouchBarButton: NSButton!
    
    /// The toolbar item that triggers all available updates to be done, or stops ongoing updates
    private var updateAllItem: NSToolbarItem?
	
	/// Whether updates are currently being checked.
	private var isCheckingForUpdates = false
        
    override func windowDidLoad() {
        super.windowDidLoad()
    
		self.window?.titlebarAppearsTransparent = true
		self.window?.title = Bundle.main.localizedInfoDictionary?[kCFBundleNameKey as String] as! String

		self.window?.toolbarStyle = .unified
		
		let toolbar = NSToolbar(identifier: "MainWindowToolbar")
		toolbar.delegate = self
		toolbar.displayMode = .iconOnly
		toolbar.allowsUserCustomization = false
		self.window?.toolbar = toolbar
		self.setProgressItemVisible(self.isCheckingForUpdates)
        
		// Set ourselves as the view menu delegate
		NSApplication.shared.mainMenu?.item(at: MainMenuItem.view.rawValue)?.submenu?.delegate = self
		
		UpdateCheckCoordinator.shared.progressDelegate = self
		
		// Keep the Update All button in sync with available updates and ongoing updates
		UpdateCheckCoordinator.shared.appProvider.addObserver(self) { [weak self] _ in
			self?.updateUpdateAllButton()
		}
		self.updateQueueObservation = NotificationCenter.default.addObserver(forName: UpdateQueue.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
			self?.updateUpdateAllButton()
		}
        
        self.window?.makeFirstResponder(self.listViewController)
        self.window?.delegate = self
        
        self.listViewController.checkForUpdates()
        self.listViewController.releaseNotesViewController = self.releaseNotesViewController

        if let splitViewController = self.contentViewController as? NSSplitViewController {
			splitViewController.splitView.autosaveName = "MainSplitView"
			
            let detailItem = splitViewController.splitViewItems[1]
            detailItem.collapseBehavior = .preferResizingSplitViewWithFixedSiblings
        }
    }

    
    // MARK: - Action Methods
    
    /// Reloads the list / checks for updates
    @IBAction func reload(_ sender: Any?) {
        self.listViewController.checkForUpdates()
    }
    
    /// Updates all apps that can be updated from within Latest.
    @IBAction func updateAll(_ sender: Any?) {
		UpdateCheckCoordinator.shared.appProvider.updateAll()
		self.updateUpdateAllButton()
    }
	
	/// Stops all ongoing updates.
	@IBAction func stopAllUpdates(_ sender: Any?) {
		UpdateQueue.shared.cancelAllOperations()
		self.updateUpdateAllButton()
	}
    	
	@IBAction func performFindPanelAction(_ sender: Any?) {
		self.window?.makeFirstResponder(self.listViewController.searchField)
	}
    
	@IBAction func visitWebsite(_ sender: NSMenuItem?) {
		NSWorkspace.shared.open(URL(string: "https://max.codes/latest")!)
    }
	
	@IBAction func donate(_ sender: NSMenuItem?) {
		NSWorkspace.shared.open(URL(string: "https://max.codes/latest/donate/")!)
	}
    
    
    // MARK: Menu Item

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let action = menuItem.action else {
            return true
        }
        
        switch action {
        case #selector(updateAll(_:)):
			return hasUpdatesAvailable
        case #selector(reload(_:)):
            return !self.isCheckingForUpdates
		case #selector(performFindPanelAction(_:)):
			// Only allow the find item
			return menuItem.tag == 1
        default:
            return true
        }
    }
    
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items.forEach { (menuItem) in
			// Sort By menu constructed dynamically
			if menuItem.identifier == NSUserInterfaceItemIdentifier(rawValue: "sortByMenu") {
				menuItem.submenu?.items = sortByMenuItems
			}

            guard let action = menuItem.action else { return }
            
            switch action {
			case #selector(toggleShowInstalledUpdates(_:)):
                menuItem.state = AppListSettings.shared.showInstalledUpdates ? .on : .off
			case #selector(toggleShowIgnoredUpdates(_:)):
                menuItem.state = AppListSettings.shared.showIgnoredUpdates ? .on : .off
            default:
                ()
            }
		}
    }
	
	private var sortByMenuItems: [NSMenuItem] {
		AppListSettings.SortOptions.allCases.map { order in
			let item = NSMenuItem(title: order.displayName, action: #selector(changeSortOrder), keyEquivalent: "")
			item.representedObject = order
			item.state = AppListSettings.shared.sortOrder == order ? .on : .off
			
			return item
		}
	}
    
    
    // MARK: - Update Checker Progress Delegate
	
	func updateCheckerDidStartScanningForApps(_ updateChecker: UpdateCheckCoordinator) {
		// Disable UI
		self.isCheckingForUpdates = true
        self.reloadItem?.isEnabled = false
        self.reloadTouchBarButton.isEnabled = false
		
		// Setup indeterminate progress indicator
		self.setProgressItemVisible(true)
		self.progressIndicator.isIndeterminate = true
        self.progressIndicator.isHidden = false
		self.progressIndicator.startAnimation(updateChecker)
	}
    
    /// This implementation activates the progress indicator, sets its max value and disables the reload button
	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didStartCheckingApps numberOfApps: Int) {
		// Setup progress indicator
		self.progressIndicator.isIndeterminate = false
        self.progressIndicator.doubleValue = 0
        self.progressIndicator.maxValue = Double(numberOfApps - 1)
	}
    
    /// Update the progress indicator
	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didCheckApp: App) {
		self.progressIndicator.increment(by: 1)
    }
	
	func updateCheckerDidFinishCheckingForUpdates(_ updateChecker: UpdateCheckCoordinator) {
		self.isCheckingForUpdates = false
		self.reloadItem?.isEnabled = true
		self.reloadTouchBarButton.isEnabled = true
		self.progressIndicator.stopAnimation(updateChecker)
		self.progressIndicator.isHidden = true
		self.setProgressItemVisible(false)
		self.updateUpdateAllButton()
	}
    
	
	// MARK: - Actions
	
	@IBAction func changeSortOrder(_ sender: NSMenuItem?) {
		AppListSettings.shared.sortOrder = sender?.representedObject as! AppListSettings.SortOptions
	}

	@IBAction func toggleShowInstalledUpdates(_ sender: NSMenuItem?) {
		AppListSettings.shared.showInstalledUpdates.toggle()
	}
	
	@IBAction func toggleShowIgnoredUpdates(_ sender: NSMenuItem?) {
		AppListSettings.shared.showIgnoredUpdates.toggle()
	}

	
	// MARK: - Accessors
	
	/// Whether there are any apps that can be updated from within Latest right now.
	private var hasUpdatesAvailable: Bool {
		!UpdateCheckCoordinator.shared.appProvider.appsReadyToUpdate.isEmpty
	}
	
	/// Observation of update progress changes.
	private var updateQueueObservation: NSObjectProtocol?
	
	/// Updates the title, state and tool tip of the Update All button.
	///
	/// While apps are being updated and no other updates are available, the button stops all updates.
	private func updateUpdateAllButton() {
		guard let item = self.updateAllItem else { return }
		
		let count = UpdateCheckCoordinator.shared.appProvider.appsReadyToUpdate.count
		let showsStopAction = count == 0 && UpdateQueue.shared.numberOfUpdatingApps > 0
		
		if showsStopAction {
			item.title = NSLocalizedString("StopAllUpdatesAction", comment: "Action to stop all ongoing updates.")
			item.action = #selector(stopAllUpdates(_:))
			item.toolTip = nil
			item.isEnabled = true
		} else {
			item.title = NSLocalizedString("UpdateAllAction", comment: "Action to update all apps that can be updated from within Latest.")
			item.action = #selector(updateAll(_:))
			
			let format = NSLocalizedString("UpdateAllToolTip", comment: "Tool tip of the Update All button. The placeholder is filled with the number of apps that will be updated.")
			item.toolTip = count > 0 ? String.localizedStringWithFormat(format, count) : nil
			item.isEnabled = count > 0
		}
		item.label = item.title
		
		// Update All is the one accented control of the window
		if #available(macOS 26.0, *) {
			item.style = count > 0 ? .prominent : .plain
		}
	}
	
	/// Adds the progress item to the toolbar while updates are checked, and removes it afterwards.
	///
	/// A hidden progress indicator would still take up space next to the reload button.
	private func setProgressItemVisible(_ visible: Bool) {
		guard let toolbar = self.window?.toolbar else { return }
		
		let index = toolbar.items.firstIndex { $0.itemIdentifier == .progress }
		if visible, index == nil {
			let reloadIndex = toolbar.items.firstIndex { $0.itemIdentifier == .reload } ?? toolbar.items.count
			toolbar.insertItem(withItemIdentifier: .progress, at: reloadIndex)
		} else if !visible, let index {
			toolbar.removeItem(at: index)
		}
	}

    
    // MARK: - Private Methods
    	
    private func showReleaseNotes(_ show: Bool, animated: Bool) {
        guard let splitViewController = self.contentViewController as? NSSplitViewController else {
            return
        }
        
        let detailItem = splitViewController.splitViewItems[1]
        
        if animated {
            detailItem.animator().isCollapsed = !show
        } else {
            detailItem.isCollapsed = !show
        }
        
        if !show {
            // Deselect current app
            self.listViewController.selectApp(at: nil)
        }
    }
	
}

extension MainWindowController: NSWindowDelegate {
	
	@available(macOS, deprecated: 11.0)
	func window(_ window: NSWindow, willPositionSheet sheet: NSWindow, using rect: NSRect) -> NSRect {
		// Always position sheets at the top of the window, ignoring toolbar insets
		return NSRect(x: rect.minX, y: window.frame.height, width: rect.width, height: rect.height)
	}
    
}


// MARK: - Toolbar

private extension NSToolbarItem.Identifier {
	
	/// The item showing the progress of update checks.
	static let progress = NSToolbarItem.Identifier("Progress")
	
	/// The item checking for updates.
	static let reload = NSToolbarItem.Identifier("Reload")
	
	/// The item updating all apps.
	static let updateAll = NSToolbarItem.Identifier("UpdateAll")
	
}

extension MainWindowController: NSToolbarDelegate {
	
	func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		// The progress item is only added while updates are checked
		return [.sidebarTrackingSeparator, .flexibleSpace, .reload, .updateAll]
	}
	
	func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		return self.toolbarDefaultItemIdentifiers(toolbar) + [.progress]
	}
	
	func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
		switch itemIdentifier {
		case .progress:
			let item = NSToolbarItem(itemIdentifier: itemIdentifier)
			item.view = self.progressIndicator
			item.label = NSLocalizedString("CheckingForUpdatesStatus", comment: "Label of the progress indicator shown while checking for updates.")
			
			return item
			
		case .reload:
			let title = NSLocalizedString("ReloadAction", comment: "Action to check all apps for updates again. Used as label of the toolbar button.")
			
			let item = NSToolbarItem(itemIdentifier: itemIdentifier)
			item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: title)
			item.label = title
			item.toolTip = title
			item.isBordered = true
			item.target = self
			item.action = #selector(reload(_:))
			item.autovalidates = false
			item.isEnabled = !self.isCheckingForUpdates
			self.reloadItem = item
			
			return item
			
		case .updateAll:
			let item = NSToolbarItem(itemIdentifier: itemIdentifier)
			item.isBordered = true
			item.target = self
			item.autovalidates = false
			self.updateAllItem = item
			self.updateUpdateAllButton()
			
			return item
			
		default:
			return nil
		}
	}
	
}
