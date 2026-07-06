import Foundation

/// A lightweight value used to pre-populate `SubscriptionFormView` when the user
/// starts adding a subscription from a catalog entry (e.g. selecting a known
/// service from `SelectSubscriptionView`).
///
/// All fields have sensible defaults so a blank prefill is equivalent to "add a
/// custom subscription". It references `SubscriptionCategory` and `IconType`,
/// which live in the app target (`Models/Subscription.swift`) and are visible
/// in-module, so `import Foundation` is sufficient.
struct SubscriptionPrefill: Hashable {
    var name: String = ""
    var category: SubscriptionCategory = .other
    var iconType: IconType = .symbol
    var iconName: String = "square.grid.2x2.fill"
    var iconURLString: String? = nil
    var iconBackgroundHex: String = "#5B6CFF"
    var websiteURLString: String? = nil
}
