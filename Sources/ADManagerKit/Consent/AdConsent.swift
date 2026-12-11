//
//  AdConsent.swift
//  ADManagerKit
//
//  Created by George on 11/12/26.
//
import Combine
import UIKit
import GoogleMobileAds
import UserMessagingPlatform

/// Consent for personalized ads (GDPR) through Google's User Messaging
/// Platform. The message itself is set up in AdMob, under
/// Privacy & messaging.
///
/// The form is never shown at launch: `refresh()` only asks Google whether
/// this person needs to consent (people in the EEA and the UK do). The form
/// appears the first time the app asks for an ad (`gather()`), and only for
/// those people. Ads are requested only once `canRequestAds` is true.
@MainActor
public final class AdConsent: ObservableObject {
    public static let shared = AdConsent()

    /// Ads may be requested: consent was given, or is not needed here.
    @Published public private(set) var canRequestAds: Bool
    /// The app must offer a way to change the choice (e.g. a settings row
    /// that calls `presentPrivacyOptions()`). True only after the person
    /// answered the form.
    @Published public private(set) var isPrivacyOptionsRequired: Bool

    /// Debug only: where the device pretends to be.
    public enum DebugRegion: Sendable {
        /// The real location.
        case none
        /// In the EEA/UK, to see the form outside Europe.
        case eea
        /// Outside any regulated region.
        case other
    }

    /// Debug only: pretend the device is in a region, e.g. `.eea` to see the
    /// form outside Europe. Set before the first `refresh()`.
    public var debugRegion: DebugRegion = .none
    /// Debug only: devices that get `debugRegion` (the hashed ID is
    /// printed in the console on the first request). Simulators always do.
    public var testDeviceIdentifiers: [String] = []

    private var info: ConsentInformation { .shared }
    private var didRefresh = false
    private var refreshTask: Task<Void, Never>?

    private init() {
        canRequestAds = ConsentInformation.shared.canRequestAds
        isPrivacyOptionsRequired =
            ConsentInformation.shared.privacyOptionsRequirementStatus == .required
    }

    /// Asks Google, without showing anything, whether consent is needed.
    /// Safe to call often; the request runs once per app session.
    public func refresh() async {
        if didRefresh { return }
        if let refreshTask { return await refreshTask.value }
        let task = Task {
            let parameters = RequestParameters()
            if debugRegion != .none || !testDeviceIdentifiers.isEmpty {
                let debug = DebugSettings()
                switch debugRegion {
                case .none: debug.geography = .disabled
                case .eea: debug.geography = .EEA
                case .other: debug.geography = .other
                }
                debug.testDeviceIdentifiers = testDeviceIdentifiers
                parameters.debugSettings = debug
            }
            do {
                try await info.requestConsentInfoUpdate(with: parameters)
                didRefresh = true
            } catch {
                // Offline or similar: the last known status stays and the
                // next call tries again.
                ADManagerKit.log("Consent update failed: \(error.localizedDescription)")
            }
            update()
        }
        refreshTask = task
        await task.value
        refreshTask = nil
    }

    /// Makes sure ads may be requested, showing the consent form first when
    /// this person must answer it and has not yet. Returns `canRequestAds`.
    @discardableResult
    public func gather(from viewController: UIViewController? = nil) async -> Bool {
        await refresh()
        if info.consentStatus == .required {
            do {
                try await ConsentForm.loadAndPresentIfRequired(
                    from: viewController ?? UIViewController.adManagerTop()
                )
            } catch {
                ADManagerKit.log("Consent form failed: \(error.localizedDescription)")
            }
        }
        update()
        return canRequestAds
    }

    /// Shows the form again so the person can change their choice.
    public func presentPrivacyOptions(from viewController: UIViewController? = nil) async {
        do {
            try await ConsentForm.presentPrivacyOptionsForm(
                from: viewController ?? UIViewController.adManagerTop()
            )
        } catch {
            ADManagerKit.log("Privacy options failed: \(error.localizedDescription)")
        }
        update()
    }

    /// Debug only: forgets the answer, so the form shows again.
    public func reset() {
        info.reset()
        didRefresh = false
        update()
    }

    private func update() {
        canRequestAds = info.canRequestAds
        isPrivacyOptionsRequired = info.privacyOptionsRequirementStatus == .required
        if canRequestAds { ADManagerKit.startSDKIfNeeded() }
    }
}

extension UIViewController {
    /// The view controller on top of the active window, to present over.
    static func adManagerTop() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
