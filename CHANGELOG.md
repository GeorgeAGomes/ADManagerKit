# Changelog

All notable changes to ADManagerKit will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- `RewardedAdManager` for rewarded ads: `preload()`, `show(onReward:)` and a published `state`; the ad unit ID comes from `REWARDED_AD_UNIT_ID` in the app's Info.plist
- `make bump*` targets and `scripts/bump_version.sh`: create the next semver tag, push it and create the GitHub Release locally with `gh`, using the version's section of this changelog (no GitHub Actions)
- `RewardedAdManager.isEnabled` lets the app switch rewarded ads off (for example from remote config)
- This changelog

### Fixed
- `scripts/bump_version.sh` refuses to run with untracked files (checks `git status --porcelain`)
- `scripts/bump_version.sh` checks `gh auth status` before creating the tag, so a tag is never pushed without its release

## [0.1.0-beta.1] - 2025-05-05

### Added
- `AdProvider` abstraction with a ready AdMob provider and runtime provider switching
- SwiftUI `BannerAdView` with predefined sizes, lifecycle callbacks and retry logic
- `registerTestDevice` for test ads
- Example app and tests
