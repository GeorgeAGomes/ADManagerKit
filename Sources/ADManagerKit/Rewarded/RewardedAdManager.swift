//
//  RewardedAdManager.swift
//  ADManagerKit
//
//  Created by George on 10/12/26.
//
import SwiftUI
import GoogleMobileAds

/// Loads and shows rewarded ads. Observe `state` to show a loading or ready
/// control, call `preload()` ahead of time and `show(onReward:)` when the
/// person chooses to watch.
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

    /// Loads an ad unless one is loaded or loading.
    public func preload() {
        guard isEnabled, state == .idle || state == .failed, let adUnitID else { return }
        state = .loading
        Task {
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
    }

    /// Shows the loaded ad. `onReward` runs only when the person earns the
    /// reward. Returns false (and starts loading) when no ad is ready.
    @discardableResult
    public func show(
        from viewController: UIViewController? = nil,
        onReward: @escaping @MainActor () -> Void
    ) -> Bool {
        guard isEnabled else { return false }
        guard let ad, let presenter = viewController ?? Self.topViewController() else {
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

    private func report(_ error: Error) {
        lastError = error
        onError?(error)
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
