import WidgetKit
import SwiftUI

// MARK: - Widget Bundle Entry Point

/// The widget extension's `@main` entry point. Combines the home-screen
/// `SubscriptionWidget` (small / medium / large) with the lock-screen
/// `LockScreenWidget` (rectangular / inline / circular) into a single bundle.
///
/// Both widgets are defined in sibling files in the widget target:
/// - `SubscriptionWidget`     -> Widgets/SubscriptionWidgets.swift
/// - `LockScreenWidget`       -> Widgets/LockScreenWidgets.swift
///
/// This file may import only WidgetKit / SwiftUI / Foundation and must not
/// reference SwiftData or the `Subscription` model. All widget data flows
/// through the shared `WidgetDataStore` / `WidgetSnapshot` types.
@main
struct SubscriptionWidgetBundle: WidgetBundle {
    var body: some Widget {
        SubscriptionWidget()
        LockScreenWidget()
    }
}
