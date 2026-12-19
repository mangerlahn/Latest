//
//  AppListSnapshot.swift
//  Latest
//
//  Created by Max Langer on 08.01.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

/// Describes the contents of the app list.
///
/// This structure supports the following states:
/// - All apps with updates available
/// - All installed apps, separated from the ones with updates through sections
/// - A filtered list of apps based on a given filter string
struct AppListSnapshot {
	
	/// The query after which apps can be filtered
	let filterQuery: String?
	
	/// The apps from which the content is created
	let apps: [App]
	
	/// Initializes the snapshot with the given list of apps and filter query.
	init(withApps apps: [App], filterQuery: String?) {
		self.filterQuery = filterQuery
		self.apps = apps
		self.entries = Self.generateEntries(from: apps, filterQuery: filterQuery)
	}
	
	/// Returns a new snapshot containing an updated filter query.
	func updated(with filterQuery: String?) -> AppListSnapshot {
		return AppListSnapshot(withApps: self.apps, filterQuery: filterQuery)
	}
	
	/// Returns an updated snapshot.
	func updated() -> AppListSnapshot {
		return AppListSnapshot(withApps: self.apps, filterQuery: self.filterQuery)
	}
	
	/// The user-facable, sorted and filtered list of apps and sections. Observers of the data store will be notified, when this list changes.
	let entries: [Entry]
	
	/// Sorts and filters all available apps based on the given filter criteria.
	private static func generateEntries(from apps: [App], filterQuery: String?) -> [Entry] {
		let settings = AppListSettings.shared
		
		let visibleApps = apps.filter { app in
			// Apply filter query
			if let filterQuery = filterQuery, !app.name.localizedCaseInsensitiveContains(filterQuery) {
				return false
			}

			// Filter unsupported apps
			if !settings.includeUnsupportedApps && !app.supported {
				return false
			}
			
			// Filter apps not using the builtin updater
			if !settings.includeAppsWithLimitedSupport && app.updateAvailable && !app.usesBuiltInUpdater {
				return false
			}
			
			return true
		}
		
		// Sort apps based on setting
		let sortedApps = visibleApps.sorted(by: { (app1, app2) -> Bool in
			switch settings.sortOrder {
			case .updateDate:
				return app1.updateDate > app2.updateDate
			case .name:
				return app1.name.lowercased() < app2.name.lowercased()
			}
		})
		
		// Group apps into sections
		let groupedApps = Dictionary(grouping: sortedApps, by: { Section.Kind(of: $0) })
		
		// While searching, all results are shown
		let isSearching = !(filterQuery?.isEmpty ?? true)
		
		return Section.Kind.allCases.flatMap { kind -> [Entry] in
			guard let apps = groupedApps[kind], !apps.isEmpty else { return [] }
			
			let isCollapsed: Bool
			switch kind {
			case .upToDate:
				isCollapsed = !isSearching && !settings.showInstalledUpdates
			case .ignored:
				isCollapsed = !isSearching && !settings.showIgnoredUpdates
			default:
				isCollapsed = false
			}
			
			let section = Section(kind: kind, numberOfApps: apps.count, isCollapsed: isCollapsed)
			return [.section(section)] + (isCollapsed ? [] : apps.map { .app($0) })
		}
	}
	

	// MARK: - Accessors
	
	/// Returns the app at the given index, if any.
	func app(at index: Int) -> App? {
		if case .app(let app) = self.entries[index] {
			return app
		}
		
		return nil
	}
	
	func index(of app: App) -> Int? {
		return self.entries.firstIndex(where: { $0.isSimilar(to: .app(app)) })
	}
	
	func contains(_ app: App) -> Bool {
		return self.apps.contains { $0.identifier == app.identifier }
	}
	
	/// Returns whether there is a section at the given index
	func isSectionHeader(at index: Int) -> Bool {
		if case .section(_) = self.entries[index] {
			return true
		}
		
		return false
	}

}

extension AppListSnapshot {
	
	/// Defines one entry in the filtered update.
	enum Entry: Equatable, Hashable {
		
		/// Represents one app in the list.
		case app(App)
		
		/// Represents one section header in the list.
		case section(Section)
		
		func isSimilar(to entry: Entry) -> Bool {
			switch self {
			case .app(let app):
				if case .app(let other) = entry {
					return app.identifier == other.identifier
				}
			case .section(let section):
				if case .section(let other) = entry {
					return section.kind == other.kind
				}
			}
			
			return false
		}
		
	}
	
	/// A section used for grouping multiple results.
	struct Section: Equatable, Hashable {
		
		/// The kinds of sections, in the order they appear in the list.
		enum Kind: CaseIterable {
			/// Apps that are currently being updated.
			case updating
			
			/// Apps whose last update failed.
			case failed
			
			/// Apps that can be updated from within Latest.
			case ready
			
			/// Apps that are updated outside of Latest, usually by opening them.
			case external
			
			/// Apps that have been updated recently.
			case recentlyUpdated
			
			/// Apps that are up to date.
			case upToDate
			
			/// Apps the user chose to ignore.
			case ignored
			
			/// Returns the section the given app belongs to.
			init(of app: App) {
				let queue = UpdateQueue.shared
				
				if app.isUpdating {
					self = .updating
				} else if app.isIgnored {
					self = .ignored
				} else if queue.wasRecentlyUpdated(app.identifier) {
					self = .recentlyUpdated
				} else if app.updateAvailable {
					if queue.failure(for: app.identifier) != nil {
						self = .failed
					} else {
						self = app.usesBuiltInUpdater ? .ready : .external
					}
				} else {
					self = .upToDate
				}
			}
			
			/// Whether the section can be collapsed by the user.
			var isCollapsible: Bool {
				switch self {
				case .upToDate, .ignored:
					return true
				default:
					return false
				}
			}
		}
		
		/// The kind of the section.
		let kind: Kind
		
		/// The number of apps this section encloses.
		let numberOfApps: Int
		
		/// Whether the apps of this section are hidden.
		let isCollapsed: Bool
		
		/// The title of the section.
		var title: String {
			switch kind {
			case .updating:
				return NSLocalizedString("UpdatingSection", comment: "Table Section Header for apps that are currently being updated")
			case .failed:
				return NSLocalizedString("FailedUpdatesSection", comment: "Table Section Header for apps whose update failed")
			case .ready:
				return NSLocalizedString("AvailableUpdatesSection", comment: "Table Section Header for available updates")
			case .external:
				return NSLocalizedString("ExternalUpdatesSection", comment: "Table Section Header for apps with updates that are installed outside of Latest, usually by opening the app")
			case .recentlyUpdated:
				return NSLocalizedString("RecentlyUpdatedSection", comment: "Table Section Header for apps that have just been updated")
			case .upToDate:
				return NSLocalizedString("InstalledAppsSection", comment: "Table Section Header for already installed apps")
			case .ignored:
				return NSLocalizedString("IgnoredAppsSection", comment: "Table Section Header for ignored apps")
			}
		}
		
		/// A shorter representation of the sections title.
		var shortTitle: String {
			switch kind {
			case .updating:
				return NSLocalizedString("UpdatingShortSection", comment: "Touch Bar section title for apps that are currently being updated")
			case .failed:
				return NSLocalizedString("FailedUpdatesShortSection", comment: "Touch Bar section title for apps whose update failed")
			case .ready:
				return NSLocalizedString("AvailableSection", comment: "Touch Bar section title for available updates")
			case .external:
				return NSLocalizedString("ExternalUpdatesShortSection", comment: "Touch Bar section title for apps with updates that are installed outside of Latest")
			case .recentlyUpdated:
				return NSLocalizedString("RecentlyUpdatedShortSection", comment: "Touch Bar section title for apps that have just been updated")
			case .upToDate:
				return NSLocalizedString("InstalledSection", comment: "Touch Bar section title for installed apps")
			case .ignored:
				return NSLocalizedString("IgnoredSection", comment: "Touch Bar section title for ignored apps")
			}
		}
		
		
		// MARK: - Protocol Overrides
		
		/// Sections are equal if they have the same kind and display the same content.
		static func ==(lhs: Section, rhs: Section) -> Bool {
			return lhs.kind == rhs.kind && lhs.numberOfApps == rhs.numberOfApps && lhs.isCollapsed == rhs.isCollapsed
		}
		
		/// Exclude the number of apps from the function
		func hash(into hasher: inout Hasher) {
			hasher.combine(kind)
		}
		
	}
}
