//
//  RewardedAdManager.swift
//  ADManagerKit
//
//  Created by George on 10/12/26.
//
import SwiftUI
import GoogleMobileAds

/// Loads and shows rewarded ads. Observe `state` to show a loading or ready
/// control, call `preload()` ahead of time and `showWhenReady(onReward:)`
/// when the person chooses to watch.
///
/// Consent (GDPR, `AdConsent`): `preload()` loads only where ads may already
/// be requested. `showWhenReady` first shows Google's consent form to people
/// in the EEA/UK who have not answered it, then loads and shows the ad.
///
/// The ad unit ID comes from the app's Info.plist (`REWARDED_AD_UNIT_ID` by
/// default), like `BannerAdView` reads `BANNER_AD_UNIT_ID`.
@MainActor
public final class RewardedAdManager: NSObject, ObservableObject, FullScreenContentDelegate {
    /// Where the ad is in its lifecycle.
    public enum State: Equatable, Sendable {
        case idle
        case loading
        case ready
        case failed
    }

    @Published public private(set) var state: State = .idle
    /// The last load or presentation error.
    @Published public private(set) var lastError: Error?

    /// Called on every load or presentation error, e.g. to log it.
    public var onError: ((Error) -> Void)?

    /// Switch for the app to turn rewarded ads off (e.g. from remote config).
    /// When false nothing loads or shows and `isAvailable` is false.
    @Published public var isEnabled: Bool = true

    private let infoPlistKey: String
    private var ad: RewardedAd?
    /// True while `showWhenReady` is asking for consent or loading.
    @Published public private(set) var isPreparing = false
    private var loadTask: Task<Void, Never>?

    /// - Parameter infoPlistKey: Info.plist key holding the rewarded ad unit ID.
    public init(infoPlistKey: String = "REWARDED_AD_UNIT_ID") {
        self.infoPlistKey = infoPlistKey
    }

    /// The ad unit ID, or nil when the key is missing or empty.
    public var adUnitID: String? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: infoPlistKey) as? String,
              !id.isEmpty else { return nil }
        return id
    }

    /// The app has an ad unit to ask for.
    public var isAvailable: Bool { isEnabled && adUnitID != nil }

    /// Loads an ad unless one is loaded or loading. Never shows the consent
    /// form: where consent is still missing it does nothing.
    public func preload() {
        guard isEnabled, state == .idle || state == .failed else { return }
        Task {
            await AdConsent.shared.refresh()
            guard AdConsent.shared.canRequestAds else { return }
            await load()
        }
    }

    /// For a tap on "watch ad": asks for consent first when this person must
    /// give it (EEA/UK, not answered yet), then loads the ad if needed and
    /// shows it. `onReward` runs only when the reward is earned. Returns
    /// false when nothing was shown (no consent, no ad, or disabled).
    @discardableResult
    public func showWhenReady(
        from viewController: UIViewController? = nil,
        onReward: @escaping @MainActor () -> Void
    ) async -> Bool {
        guard isEnabled, adUnitID != nil, !isPreparing else { return false }
        isPreparing = true
        defer { isPreparing = false }
        guard await AdConsent.shared.gather(from: viewController) else {
            // Consent could not be checked (offline, or no message set up in
            // AdMob): no ad may be requested, so report it like a failed load.
            state = .failed
            return false
        }
        if state != .ready { await load() }
        guard state == .ready else { return false }
        return show(from: viewController, onReward: onReward)
    }

    /// Shows the loaded ad. `onReward` runs only when the person earns the
    /// reward. Returns false (and starts loading) when no ad is ready.
    /// Prefer `showWhenReady`, which also handles consent.
    @discardableResult
    public func show(
        from viewController: UIViewController? = nil,
        onReward: @escaping @MainActor () -> Void
    ) -> Bool {
        // Consent can be withdrawn (privacy options) after an ad was loaded.
        guard isEnabled, AdConsent.shared.canRequestAds else { return false }
        guard let ad, let presenter = viewController ?? UIViewController.adManagerTop() else {
            preload()
            return false
        }
        self.ad = nil
        state = .idle
        ad.present(from: presenter) {
            onReward()
        }
        return true
    }

    // MARK: FullScreenContentDelegate

    /// The next ad starts loading as soon as this one closes.
    public func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        preload()
    }

    public func ad(
        _ ad: FullScreenPresentingAd,
        didFailToPresentFullScreenContentWithError error: Error
    ) {
        report(error)
        preload()
    }

    // MARK: Private

    /// Loads one ad; concurrent callers wait for the same load.
    private func load() async {
        if let loadTask { return await loadTask.value }
        // Checked again here: ads may be switched off while consent was awaited.
        guard isEnabled, state != .ready, let adUnitID, AdConsent.shared.canRequestAds else { return }
        state = .loading
        let task = Task {
            do {
                let ad = try await RewardedAd.load(with: adUnitID, request: Request())
                ad.fullScreenContentDelegate = self
                self.ad = ad
                state = .ready
            } catch {
                report(error)
                state = .failed
            }
        }
        loadTask = task
        await task.value
        loadTask = nil
    }

    private func report(_ error: Error) {
        lastError = error
        onError?(error)
    }
}
