//
//  AppGroup.swift
//  Tabi
//
//  SHARED FILE — compiled into BOTH the app target ("SubscriptionTracker")
//  and the widget extension target ("SubscriptionWidgets").
//
//  This file may import Foundation / SwiftUI ONLY.
//  It must NOT import SwiftData and must NOT reference the Subscription @Model type.
//

import Foundation
import SwiftUI

// MARK: - App Group

/// Central definition of the shared App Group used to pass data between the
/// main app and the widget extension (via a shared `UserDefaults` suite).
enum AppGroup {
    /// The App Group identifier. Must match the entitlement on both targets.
    static let id = "group.com.codedharmony.tabi"

    /// Shared `UserDefaults` backed by the App Group suite.
    /// Falls back to `.standard` if the suite is unavailable (e.g. misconfigured
    /// entitlements) so the app never crashes in development.
    static let defaults: UserDefaults = UserDefaults(suiteName: id) ?? .standard
}

// MARK: - Settings Keys

/// Stable string keys for persisted user settings. Shared so both the app and
/// the widget read/write the same values.
enum SettingsKeys {
    static let defaultCurrency = "defaultCurrency"
    static let conversionEnabled = "conversionEnabled"
    static let hasOnboarded = "hasOnboarded"
    static let appearance = "appearance"
}

// MARK: - Appearance Mode

/// The user's preferred color scheme. `system` defers to the device setting,
/// while `light` / `dark` pin the app to a single appearance.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    /// The SwiftUI color scheme to force, or `nil` to follow the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }

    var title: String {
        switch self {
        case .system: return "System"
        case .light:  return "Light"
        case .dark:   return "Dark"
        }
    }

    var subtitle: String {
        switch self {
        case .system: return "Match your device appearance."
        case .light:  return "Always use the light theme."
        case .dark:   return "Always use the dark theme."
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light:  return "sun.max.fill"
        case .dark:   return "moon.fill"
        }
    }
}

// MARK: - App Settings

/// Observable settings store backed by the shared App Group `UserDefaults`.
///
/// Uses `@AppStorage(store: AppGroup.defaults)` so changes made in the app are
/// immediately visible to the widget extension (and vice versa). Inject via
/// `@EnvironmentObject` throughout the app.
@MainActor
final class AppSettings: ObservableObject {

    /// ISO currency code used as the default / display currency (e.g. "USD").
    @AppStorage(SettingsKeys.defaultCurrency, store: AppGroup.defaults)
    var defaultCurrencyCode: String = "USD"

    /// When `true`, each subscription's cost is converted to the default
    /// currency for totals. When `false`, raw mixed-currency values are shown.
    @AppStorage(SettingsKeys.conversionEnabled, store: AppGroup.defaults)
    var conversionEnabled: Bool = true

    /// Whether the user has completed the onboarding flow.
    @AppStorage(SettingsKeys.hasOnboarded, store: AppGroup.defaults)
    var hasOnboarded: Bool = false

    /// The user's preferred color scheme (System / Light / Dark).
    @AppStorage(SettingsKeys.appearance, store: AppGroup.defaults)
    var appearanceMode: AppearanceMode = .system

    init() {}
}
