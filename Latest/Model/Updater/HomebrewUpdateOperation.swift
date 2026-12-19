//
//  HomebrewUpdateOperation.swift
//  Latest
//
//  Created by LWaetzig on 19.12.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Foundation

/// The operation updating apps that were installed using Homebrew.
///
/// Runs `brew upgrade --cask` for the cask that installed the app.
class HomebrewUpdateOperation: UpdateOperation, @unchecked Sendable {
	
	/// Homebrew can't run multiple commands at the same time. Updates are performed one after another on this queue.
	private static let queue = DispatchQueue(label: "HomebrewUpdateQueue", qos: .userInitiated)
	
	/// The token of the cask to be upgraded.
	private let caskToken: String
	
	/// The Homebrew installation performing the update.
	private let homebrew: Homebrew
	
	/// The running Homebrew process.
	private var process: Process?
	
	/// Guards access to the process and cancellation.
	private let processLock = NSLock()
	
	/// Initializes the operation for upgrading the given cask.
	init(caskToken: String, homebrew: Homebrew, bundleIdentifier: String, appIdentifier: App.Bundle.Identifier) {
		self.caskToken = caskToken
		self.homebrew = homebrew
		
		super.init(bundleIdentifier: bundleIdentifier, appIdentifier: appIdentifier)
	}
	
	
	// MARK: - Operation Overrides
	
	override func execute() {
		super.execute()
		
		// Wait for other Homebrew updates to complete
		progressState = .pending
		
		Self.queue.async {
			let launchedProcess: Process?
			do {
				launchedProcess = try self.launchProcess()
			} catch {
				self.finish(with: error)
				return
			}
			
			// The operation was cancelled while waiting
			guard let process = launchedProcess else {
				self.finish()
				return
			}
			
			self.progressState = .installing
			
			// Read the output before waiting for the process to exit, so it can't block on a full pipe
			let outputData = (process.standardOutput as? Pipe)?.fileHandleForReading.readDataToEndOfFile() ?? Data()
			process.waitUntilExit()
			
			self.processLock.lock()
			self.process = nil
			self.processLock.unlock()
			
			guard !self.isCancelled else {
				self.finish()
				return
			}
			
			let output = String(decoding: outputData, as: UTF8.self)
			if let error = Self.error(forOutput: output, terminationStatus: process.terminationStatus) {
				self.finish(with: error)
			} else {
				self.finish()
			}
		}
	}
	
	override func cancel() {
		super.cancel()
		
		processLock.lock()
		let process = self.process
		processLock.unlock()
		
		// Stop a running upgrade. The operation finishes once the process exited.
		// An operation still waiting for its turn finishes right away.
		if let process {
			process.terminate()
		} else if isExecuting {
			finish()
		}
	}
	
	
	// MARK: - Process Handling
	
	/// Launches the Homebrew process upgrading the cask.
	///
	/// Returns `nil` if the operation has been cancelled.
	private func launchProcess() throws -> Process? {
		let process = Process()
		process.executableURL = homebrew.executableURL
		process.arguments = ["upgrade", "--cask", caskToken]
		
		// Apps don't inherit the PATH of the user's shell
		var environment = ProcessInfo.processInfo.environment
		let binURL = homebrew.executableURL.deletingLastPathComponent()
		environment["PATH"] = [binURL.path, "/usr/bin", "/bin", "/usr/sbin", "/sbin", environment["PATH"]].compactMap { $0 }.joined(separator: ":")
		environment["HOMEBREW_NO_COLOR"] = "1"
		environment["HOMEBREW_NO_ENV_HINTS"] = "1"
		process.environment = environment
		
		// Homebrew must never wait for input, like a password prompt for sudo
		let pipe = Pipe()
		process.standardOutput = pipe
		process.standardError = pipe
		process.standardInput = FileHandle.nullDevice
		
		processLock.lock()
		defer { processLock.unlock() }
		
		guard !isCancelled else { return nil }
		try process.run()
		self.process = process
		
		return process
	}
	
	/// Returns an error describing why the upgrade failed, if it did.
	static func error(forOutput output: String, terminationStatus: Int32) -> Error? {
		let lines = output.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
		
		// Homebrew skips casks it considers up to date
		let skippedUpgrade = lines.contains { $0.hasPrefix("Warning: Not upgrading") }
		guard terminationStatus != 0 || skippedUpgrade else {
			return nil
		}
		
		let title = skippedUpgrade ?
			NSLocalizedString("HomebrewSkippedUpgradeError", comment: "Error shown when Homebrew did not install an update because it considers the app up to date.") :
			NSLocalizedString("HomebrewUpgradeFailedError", comment: "Error shown when updating an app using Homebrew failed.")
		
		// Show the most relevant output, which is usually at the end
		let relevantLines = lines.filter { $0.hasPrefix("Error:") || $0.hasPrefix("Warning:") }
		let description = (relevantLines.isEmpty ? Array(lines.suffix(3)) : Array(relevantLines.suffix(3))).joined(separator: "\n")
		
		return LatestError.custom(title: title, description: description.isEmpty ? nil : description)
	}
	
}
