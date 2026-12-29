//
//  WebContentLoader.swift
//  Latest
//
//  Created by Max Langer on 26.09.23.
//  Copyright © 2023 Max Langer. All rights reserved.
//

import WebKit

/// Loads a release notes page, including content populated by scripts.
class WebContentLoader: NSObject {

	private var contentUpdateHandler: ((Result<NSAttributedString, Error>) -> Void)?
	private var navigation: WKNavigation?
	private var isConverting = false
	private var needsUpdate = false
	private var lastHTML: String?

	func load(from url: URL, contentUpdateHandler: @escaping (Result<NSAttributedString, Error>) -> Void) {
		self.contentUpdateHandler = contentUpdateHandler
		navigation = webView.load(URLRequest(url: url))
	}

	func cancel() {
		contentUpdateHandler = nil
		webView.configuration.userContentController.removeScriptMessageHandler(forName: "updateHandler")
		webView.stopLoading()
	}

	private lazy var webView: WKWebView = {
		let config = WKWebViewConfiguration()
		let source = """
			let observer = new MutationObserver(function() {
				window.webkit.messageHandlers.updateHandler.postMessage("contentsUpdated");
			});
			observer.observe(document, { childList: true, subtree: true });
		"""

		let script = WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
		config.userContentController.addUserScript(script)
		config.userContentController.add(self, name: "updateHandler")

		let webView = WKWebView(frame: .zero, configuration: config)
		webView.navigationDelegate = self
		if #available(macOS 14.0, *) {
			webView.configuration.preferences.inactiveSchedulingPolicy = .none
		}

		return webView
	}()

	/// Coalesce mutations during conversion into a single read of the latest document.
	private func notifyContentUpdate() {
		guard contentUpdateHandler != nil else { return }
		guard !isConverting else {
			needsUpdate = true
			return
		}

		isConverting = true
		// Scripts have already run. Avoid loading them or embedded players again during import.
		let snapshot = """
			(() => {
				const root = document.documentElement.cloneNode(true);
				root.querySelectorAll("script, video, audio, iframe").forEach(node => node.remove());
				return [root.outerHTML, document.body.innerText];
			})()
		"""
		webView.evaluateJavaScript(snapshot) { [weak self] value, error in
			guard let self, self.contentUpdateHandler != nil else { return }
			guard let page = value as? [String], page.count == 2 else {
				self.finishUpdate(.failure(error ?? LatestError.releaseNotesUnavailable))
				return
			}

			let html = page[0], text = page[1]
			guard html != self.lastHTML else {
				self.finishUpdate(nil)
				return
			}
			self.lastHTML = html
			ReleaseNotesConverter.convert(html: html, baseURL: self.webView.url) { [weak self] result in
				// A slow resource can time out the import. Use the already rendered text instead of retrying.
				if case .failure = result, !text.isEmpty {
					self?.finishUpdate(.success(NSAttributedString(string: text)))
				} else {
					self?.finishUpdate(result)
				}
			}
		}
	}

	private func finishUpdate(_ result: Result<NSAttributedString, Error>?) {
		if let result {
			contentUpdateHandler?(result)
		}
		isConverting = false
		if needsUpdate {
			needsUpdate = false
			notifyContentUpdate()
		}
	}
}

extension WebContentLoader: WKNavigationDelegate {

	func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
		guard navigation == self.navigation else { return }
		notifyContentUpdate()
	}

	func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
		guard navigation == self.navigation else { return }
		contentUpdateHandler?(.failure(error))
	}

	func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
		guard navigation == self.navigation else { return }
		contentUpdateHandler?(.failure(error))
	}
}

extension WebContentLoader: WKScriptMessageHandler {

	func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
		guard message.name == "updateHandler" else { return }
		notifyContentUpdate()
	}
}
