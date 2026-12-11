//
//  ADManagerKit.swift
//  ADManagerKit
//
//  Created by George on 03/05/25.
//

import Foundation
import GoogleMobileAds
import UserMessagingPlatform
import os

/// A wrapper to simplify configuration and initialization of the Google Mobile Ads SDK.
/// Use `start(completionHandler:)` to set up test device IDs and start the SDK.
public class ADManagerKit {

    public init() { }

    /// Checks consent (without showing any form) and starts the Google
    /// Mobile Ads SDK once ads may be requested. Where consent is still
    /// missing (EEA/UK), the SDK starts after `AdConsent.shared.gather()`,
    /// so `completionHandler` may run later.
    /// - Parameter completionHandler: Optional callback invoked when initialization completes.
	@MainActor public func start(
		completionHandler: GADInitializationCompletionHandler?
	) {
		guard let _ = Bundle.main.infoDictionary?["ADMOB_APP_ID"] as? String else {
			fatalError("ADMOB_APP_ID is missing from Bundle")
		}

		Self.startCompletion = completionHandler
		if ConsentInformation.shared.canRequestAds { Self.startSDKIfNeeded() }
		Task { await AdConsent.shared.refresh() }
    }

	public func registerTestDevice(_ identifier: String) {
		MobileAds.shared.requestConfiguration.testDeviceIdentifiers = [identifier]
	}

	// MARK: Internal

	@MainActor private static var didStartSDK = false
	@MainActor private static var startCompletion: GADInitializationCompletionHandler?

	/// Starts the SDK once, only when consent allows ad requests.
	@MainActor static func startSDKIfNeeded() {
		guard !didStartSDK, ConsentInformation.shared.canRequestAds else { return }
		didStartSDK = true
		MobileAds.shared.start(completionHandler: startCompletion)
		startCompletion = nil
	}

	private static let logger = Logger(subsystem: "ADManagerKit", category: "ads")

	static func log(_ message: String) {
		logger.error("\(message, privacy: .public)")
	}
}
