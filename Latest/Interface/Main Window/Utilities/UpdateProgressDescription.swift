//
//  UpdateProgressDescription.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Foundation

extension UpdateOperation.ProgressState {

	/// Whether the state describes an update that is currently in progress.
	var isInProgress: Bool {
		switch self {
		case .none, .error:
			return false
		default:
			return true
		}
	}

	/// The progress of the update between 0 and 1, or `nil` if the progress is indeterminate.
	var fractionCompleted: Double? {
		switch self {
		case .downloading(let loadedSize, let totalSize):
			guard totalSize > 0 else { return nil }

			// Downloading goes to 75% of the progress
			return (Double(loadedSize) / Double(totalSize)) * 0.75
		case .extracting(let progress):
			// Extracting covers the remaining progress
			return 0.75 + (progress * 0.25)
		default:
			return nil
		}
	}

	/// A short title describing the current step of the update, like "Downloading".
	var localizedTitle: String? {
		switch self {
		case .none, .error:
			return nil
		case .pending:
			return NSLocalizedString("WaitingUpdateStatus", comment: "Update progress state of waiting to start an update")
		case .initializing:
			return NSLocalizedString("InitializingUpdateStatus", comment: "Update progress state of initializing an update")
		case .downloading:
			return NSLocalizedString("DownloadingUpdateTitle", comment: "Short update progress state of downloading an update, shown above a progress bar.")
		case .extracting:
			return NSLocalizedString("ExtractingUpdateStatus", comment: "Update progress state of extracting the downloaded update")
		case .installing:
			return NSLocalizedString("InstallingUpdateStatus", comment: "Update progress state of installing an update")
		case .cancelling:
			return NSLocalizedString("CancellingUpdateStatus", comment: "Update progress state of cancelling an update")
		}
	}

	/// Details about the progress of the current step, shown below its title, like "3 MB of 21 MB".
	var localizedProgressDetail: String? {
		guard case .downloading(let loadedSize, let totalSize) = self, totalSize > 0 else { return nil }
		
		let byteFormatter = ByteCountFormatter()
		byteFormatter.countStyle = .file
		
		let formatString = NSLocalizedString("DownloadProgressDescription", comment: "Progress of a download, shown below the title 'Downloading'. The first %@ stands for the already downloaded bytes, the second one for the total amount of bytes, e.g. '3 MB of 21 MB'")
		return String.localizedStringWithFormat(formatString, byteFormatter.string(fromByteCount: loadedSize), byteFormatter.string(fromByteCount: totalSize))
	}
	
	/// A description of the current step of the update, like "Downloading 3 MB of 21 MB".
	var localizedDescription: String? {
		switch self {
		case .downloading(let loadedSize, let totalSize):
			let byteFormatter = ByteCountFormatter()
			byteFormatter.countStyle = .file

			let formatString = NSLocalizedString("DownloadingUpdateStatus", comment: "Update progress state of downloading an update. The first %@ stands for the already downloaded bytes, the second one for the total amount of bytes. One expected output would be 'Downloading 3 MB of 21 MB'")
			return String.localizedStringWithFormat(formatString, byteFormatter.string(fromByteCount: loadedSize), byteFormatter.string(fromByteCount: totalSize))
		case .error(let error):
			return error.localizedDescription
		default:
			return localizedTitle
		}
	}

}
