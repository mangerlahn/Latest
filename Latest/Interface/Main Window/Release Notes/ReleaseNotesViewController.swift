//
//  UpdateDetailsViewController.swift
//  Latest
//
//  Created by Max Langer on 26.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Cocoa
import WebKit

/// The container for release notes content
fileprivate enum ReleaseNotesContent {
	
	/// The possible values when loading release notes content
	enum ContentType {
		
		/// The release notes view should display a loading indicator.
		case loading
		
		/// The release notes should display an error.
		case error
		
		/// Release notes contents should be displayed.
		case text
		
		/// Whether the currently displayed content is scrollable.
		var isScrollable: Bool {
			switch self {
				case .loading, .error:
					return false
					
				case .text:
					return true
			}
		}
	}
    
    /// The loading screen, presenting an activity indicator
    case loading(ReleaseNotesLoadingViewController?)
    
    /// The error screen, explaining what went wrong
    case error(ReleaseNotesErrorViewController?)
    
    /// The actual content
    case text(ReleaseNotesTextViewController?)
    
	/// Exposes the view controller holding the release notes, if available.
    var textController: ReleaseNotesTextViewController? {
        switch self {
        case .text(let controller):
            return controller
        default:
            return nil
        }
    }
    
	/// Exposes the view controller indicating a loading action, if available.
	var loadingController: ReleaseNotesLoadingViewController? {
        switch self {
        case .loading(let controller):
            return controller
        default:
            return nil
        }
	}
	
	/// Exposes the view controller holding an error, if available.
    var errorController: ReleaseNotesErrorViewController? {
        switch self {
        case .error(let controller):
            return controller
        default:
            return nil
        }
    }
    
    /// Returns the current view controller
    var controller: NSViewController? {
        switch self {
        case .loading(let controller):
            return controller
        case .error(let controller):
            return controller
        case .text(let controller):
            return controller
        }
    }
}

/**
 This is a super rudimentary implementation of an release notes viewer.
 It can open urls or display HTML strings right away.
 */
class ReleaseNotesViewController: NSViewController {
    
	/// The background of the header showing information about the app.
	private let appInfoBackgroundView = NSVisualEffectView()
	
	/// The header showing information about the app.
	private let appInfoView = AppInfoHeaderView()
	
	private let releaseNotesProvider = ReleaseNotesProvider()
    
	/// The app currently presented
	private(set) var app: App?
    
    /// The current content presented on screen
    private var content: ReleaseNotesContent?
	
	/// The top inset currently applied to the release notes.
	private var appliedInset: CGFloat?

    // MARK: - View Lifecycle
	
	override func viewDidLoad() {
		super.viewDidLoad()
		
		appInfoBackgroundView.material = .headerView
		appInfoBackgroundView.blendingMode = .withinWindow
		appInfoBackgroundView.state = .followsWindowActiveState
		appInfoBackgroundView.translatesAutoresizingMaskIntoConstraints = false
		view.addSubview(appInfoBackgroundView)
		
		appInfoView.supportInfoHandler = { [weak self] anchor in
			self?.showSupportInfo(relativeTo: anchor)
		}
		appInfoBackgroundView.addSubview(appInfoView)
		
		let separator = NSBox()
		separator.boxType = .separator
		separator.translatesAutoresizingMaskIntoConstraints = false
		appInfoBackgroundView.addSubview(separator)
		
		NSLayoutConstraint.activate([
			appInfoBackgroundView.topAnchor.constraint(equalTo: view.topAnchor),
			appInfoBackgroundView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
			appInfoBackgroundView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
			
			// Keep the header below the toolbar
			appInfoView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
			appInfoView.leadingAnchor.constraint(equalTo: appInfoBackgroundView.leadingAnchor, constant: 24),
			appInfoView.trailingAnchor.constraint(equalTo: appInfoBackgroundView.trailingAnchor, constant: -24),
			appInfoView.bottomAnchor.constraint(equalTo: appInfoBackgroundView.bottomAnchor, constant: -18),
			
			separator.leadingAnchor.constraint(equalTo: appInfoBackgroundView.leadingAnchor),
			separator.trailingAnchor.constraint(equalTo: appInfoBackgroundView.trailingAnchor),
			separator.bottomAnchor.constraint(equalTo: appInfoBackgroundView.bottomAnchor)
		])
	}
    
    override func viewWillAppear() {
        super.viewWillAppear()
		
		if self.app == nil {
			self.setEmptyState()
		}
	}
	
	override func viewDidLayout() {
		super.viewDidLayout()
		
		// The header changes its height, for example when an update starts
		guard self.appliedInset != self.headerHeight else { return }
		self.appliedInset = self.headerHeight
		
		DispatchQueue.main.async { [weak self] in
			self?.updateInsets()
		}
	}
    
    
    // MARK: - Display Methods
    
    /**
     Loads the content of the URL and displays them
     - parameter content: The content to be displayed
     */
	func display(releaseNotesFor app: App?) {
		guard let app = app else {
			self.setEmptyState()
			return
		}
		
        self.display(app)

		// Delay the loading screen to avoid flickering
		let timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) { (_) in
			self.loadContent(.loading)
		}
		releaseNotesProvider.releaseNotes(for: app) { result in
			timer.invalidate()

			switch result {
				case .success(let releaseNotes):
					self.update(with: releaseNotes)
				case .failure(let error):
					self.show(error)
			}
		}
    }
	
	/// Updates the information about the presented app, without reloading its release notes.
	func updateAppInformation(with app: App) {
		guard app.identifier == self.app?.identifier else { return }
		self.display(app)
	}
	
    
    // MARK: - User Interface Stuff
    
    private func display(_ app: App) {
        self.appInfoBackgroundView.isHidden = false
        self.app = app
		self.appInfoView.display(app)
        
        self.updateInsets()
    }
	
	/// Presents information about how well the app is supported.
	private func showSupportInfo(relativeTo anchor: NSView) {
		let storyboard = NSStoryboard(name: "Main", bundle: nil)
		guard let controller = storyboard.instantiateController(withIdentifier: "SupportStatusInfoViewController") as? SupportStatusInfoViewController else { return }
		
		controller.app = self.app
		self.present(controller, asPopoverRelativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY, behavior: .transient)
	}
	
	private func setEmptyState() {
		self.app = nil
		
		// Prepare for empty state
		let error = LatestError.custom(title: NSLocalizedString("NoAppSelectedTitle", comment: "Title of release notes empty state"),
									   description: NSLocalizedString("NoAppSelectedDescription", comment: "Description of release notes empty state"))
		self.show(error)

		self.appInfoBackgroundView.isHidden = true
	}
        
	private func loadContent(_ type: ReleaseNotesContent.ContentType) {
        // Remove the old content
        if let oldController = self.content?.controller {
            oldController.view.removeFromSuperview()
            oldController.removeFromParent()
        }
            
        self.initializeContent(of: type)
        
        guard let controller = self.content?.controller else { return }
        let view = controller.view
        
        self.addChild(controller)
        self.view.addSubview(view, positioned: .below, relativeTo: self.view.subviews.first)
        view.translatesAutoresizingMaskIntoConstraints = false
        
		let topAnchor = type.isScrollable || self.app == nil ? self.view.topAnchor : appInfoBackgroundView.bottomAnchor
		
        var constraints = [NSLayoutConstraint]()
        
        constraints.append(topAnchor.constraint(equalTo: view.topAnchor, constant: 0))
        constraints.append(self.view.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: 0))
        constraints.append(self.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0))
        constraints.append(self.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0))
        
        NSLayoutConstraint.activate(constraints)
		
		self.updateInsets()
    }
        
    private func initializeContent(of type: ReleaseNotesContent.ContentType) {
        switch type {
        case .loading:
            let controller = ReleaseNotesLoadingViewController.fromStoryboard()
            self.content = .loading(controller)
        case .error:
            let controller = ReleaseNotesErrorViewController.fromStoryboard()
            self.content = .error(controller)
        case .text:
            let controller = ReleaseNotesTextViewController.fromStoryboard()
            self.content = .text(controller)
        }
    }
    
    /// This method unwraps the data into a string, that is then formatted and displayed.
	///
	/// - parameter data: The data to be displayed. It has to be some text or HTML, other types of data will result in an error message displayed to the user
    private func update(with string: NSAttributedString) {
        self.loadContent(.text)
        self.content?.textController?.set(string)
        self.updateInsets()
    }
    
	/// The height of the header, which overlaps the release notes.
	private var headerHeight: CGFloat {
		return self.appInfoBackgroundView.isHidden ? 0 : self.appInfoBackgroundView.frame.size.height
	}
	
    /// Updates the top inset of the release notes scrollView
    private func updateInsets() {
		let inset = self.headerHeight
		self.appliedInset = inset
        self.content?.textController?.updateInsets(with: inset)
    }
    
    /// Switches the content to error and displays the localized error
    private func show(_ error: Error) {
        self.loadContent(.error)
        self.content?.errorController?.show(error)
    }
	
}
