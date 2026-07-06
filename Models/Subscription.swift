import Foundation
import SwiftData
import SwiftUI

// MARK: - Billing Cycle

enum BillingCycle: String, Codable, CaseIterable, Identifiable {
    case weekly
    case monthly
    case yearly
    case custom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .weekly:  return "Weekly"
        case .monthly: return "Monthly"
        case .yearly:  return "Yearly"
        case .custom:  return "Custom"
        }
    }

    /// Approximate length of one billing period in days. Used for cost normalization.
    var approximateDays: Double {
        switch self {
        case .weekly:  return 7
        case .monthly: return 30.4368
        case .yearly:  return 365.25
        case .custom:  return 30.4368
        }
    }
}

// MARK: - Icon Type

enum IconType: String, Codable {
    case symbol
    case remote
    case monogram
}

// MARK: - After-Trial Behavior

/// What happens when a free trial ends.
enum AfterTrialBehavior: String, Codable, CaseIterable, Identifiable {
    case renews   // converts to a paid subscription
    case cancels  // simply ends, no charge

    var id: String { rawValue }

    var label: String {
        switch self {
        case .renews:  return "Converts to paid"
        case .cancels: return "Cancels automatically"
        }
    }

    var shortLabel: String {
        switch self {
        case .renews:  return "Renews"
        case .cancels: return "Cancels"
        }
    }
}

// MARK: - Subscription Category

enum SubscriptionCategory: String, Codable, CaseIterable, Identifiable {
    case streaming
    case music
    case cloud
    case software
    case gaming
    case fitness
    case food
    case education
    case finance
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .streaming:  return "Streaming"
        case .music:      return "Music"
        case .cloud:      return "Cloud Storage"
        case .software:   return "Software"
        case .gaming:     return "Gaming"
        case .fitness:    return "Fitness"
        case .food:       return "Food & Drink"
        case .education:  return "Education"
        case .finance:    return "Finance"
        case .other:      return "Other"
        }
    }

    /// SF Symbol representing the category.
    var symbol: String {
        switch self {
        case .streaming:  return "play.tv.fill"
        case .music:      return "music.note"
        case .cloud:      return "cloud.fill"
        case .software:   return "app.badge.fill"
        case .gaming:     return "gamecontroller.fill"
        case .fitness:    return "figure.run"
        case .food:       return "fork.knife"
        case .education:  return "graduationcap.fill"
        case .finance:    return "creditcard.fill"
        case .other:      return "square.grid.2x2.fill"
        }
    }
}

// MARK: - Subscription Model

@Model
final class Subscription {
    // IMPORTANT CloudKit rules: NO @Attribute(.unique); every stored property has a default value.
    var id: UUID = UUID()
    var name: String = ""
    var price: Double = 0
    var currencyCode: String = "USD"
    var billingCycleRaw: String = BillingCycle.monthly.rawValue
    var customBillingIntervalDays: Int = 30
    var startDate: Date = Date.now
    var nextRenewalDate: Date = Date.now
    var categoryRaw: String = SubscriptionCategory.other.rawValue
    var iconTypeRaw: String = IconType.symbol.rawValue
    var iconName: String = "square.grid.2x2.fill"
    var iconURLString: String? = nil
    var iconBackgroundHex: String = "#5B6CFF"
    var reminderEnabled: Bool = true
    var reminderOffsetDays: Int = 1
    var notes: String = ""
    var isArchived: Bool = false
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    // MARK: Trial support
    // A subscription can begin as a free trial. During the trial the effective
    // recurring cost is `priceAfterTrial`; once the trial ends it behaves like a
    // normal paid subscription (or cancels). All defaulted for CloudKit safety.
    var isTrial: Bool = false
    var trialStartDate: Date = Date.now
    var trialEndDate: Date = Date.now
    var priceAfterTrial: Double = 0
    var afterTrialBehaviorRaw: String = AfterTrialBehavior.renews.rawValue
    var trialReminderOffsetDays: Int = 2
    var websiteURLString: String? = nil

    init(
        id: UUID = UUID(),
        name: String = "",
        price: Double = 0,
        currencyCode: String = "USD",
        billingCycleRaw: String = BillingCycle.monthly.rawValue,
        customBillingIntervalDays: Int = 30,
        startDate: Date = Date.now,
        nextRenewalDate: Date = Date.now,
        categoryRaw: String = SubscriptionCategory.other.rawValue,
        iconTypeRaw: String = IconType.symbol.rawValue,
        iconName: String = "square.grid.2x2.fill",
        iconURLString: String? = nil,
        iconBackgroundHex: String = "#5B6CFF",
        reminderEnabled: Bool = true,
        reminderOffsetDays: Int = 1,
        notes: String = "",
        isArchived: Bool = false,
        createdAt: Date = Date.now,
        updatedAt: Date = Date.now,
        isTrial: Bool = false,
        trialStartDate: Date = Date.now,
        trialEndDate: Date = Date.now,
        priceAfterTrial: Double = 0,
        afterTrialBehaviorRaw: String = AfterTrialBehavior.renews.rawValue,
        trialReminderOffsetDays: Int = 2,
        websiteURLString: String? = nil
    ) {
        self.id = id
        self.name = name
        self.price = price
        self.currencyCode = currencyCode
        self.billingCycleRaw = billingCycleRaw
        self.customBillingIntervalDays = customBillingIntervalDays
        self.startDate = startDate
        self.nextRenewalDate = nextRenewalDate
        self.categoryRaw = categoryRaw
        self.iconTypeRaw = iconTypeRaw
        self.iconName = iconName
        self.iconURLString = iconURLString
        self.iconBackgroundHex = iconBackgroundHex
        self.reminderEnabled = reminderEnabled
        self.reminderOffsetDays = reminderOffsetDays
        self.notes = notes
        self.isArchived = isArchived
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isTrial = isTrial
        self.trialStartDate = trialStartDate
        self.trialEndDate = trialEndDate
        self.priceAfterTrial = priceAfterTrial
        self.afterTrialBehaviorRaw = afterTrialBehaviorRaw
        self.trialReminderOffsetDays = trialReminderOffsetDays
        self.websiteURLString = websiteURLString
    }
}

// MARK: - Computed Helpers

extension Subscription {

    /// Bridges the raw billing-cycle string to its enum, defaulting to `.monthly`.
    var billingCycle: BillingCycle {
        get { BillingCycle(rawValue: billingCycleRaw) ?? .monthly }
        set { billingCycleRaw = newValue.rawValue }
    }

    /// Bridges the raw category string to its enum, defaulting to `.other`.
    var category: SubscriptionCategory {
        get { SubscriptionCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    /// Bridges the raw icon-type string to its enum, defaulting to `.symbol`.
    var iconType: IconType {
        get { IconType(rawValue: iconTypeRaw) ?? .symbol }
        set { iconTypeRaw = newValue.rawValue }
    }

    /// The icon background as a SwiftUI Color, parsed from the stored hex.
    var iconBackgroundColor: Color {
        Color(hex: iconBackgroundHex)
    }

    /// Bridges the raw after-trial behavior string to its enum.
    var afterTrialBehavior: AfterTrialBehavior {
        get { AfterTrialBehavior(rawValue: afterTrialBehaviorRaw) ?? .renews }
        set { afterTrialBehaviorRaw = newValue.rawValue }
    }

    /// `true` while this is a trial that has not yet ended.
    var isActiveTrial: Bool {
        isTrial && Calendar.current.startOfDay(for: trialEndDate) >= Calendar.current.startOfDay(for: .now)
    }

    /// The recurring price used for projections and totals. During a trial this is
    /// the post-trial price (so the dashboard reflects future spend); otherwise the
    /// regular price.
    var effectivePrice: Double {
        isTrial ? priceAfterTrial : price
    }

    /// Optional website/app link as a URL.
    var websiteURL: URL? {
        websiteURLString.flatMap { URL(string: $0.contains("://") ? $0 : "https://\($0)") }
    }

    /// Number of days in one billing period. Custom cycles use the configured
    /// interval (never less than 1 day to avoid divide-by-zero).
    var cycleDays: Double {
        switch billingCycle {
        case .custom:
            return Double(max(1, customBillingIntervalDays))
        default:
            return billingCycle.approximateDays
        }
    }

    /// Normalized cost per (average) month in the subscription's own currency.
    /// Uses `effectivePrice` so trials project their post-trial cost.
    var monthlyCost: Double {
        effectivePrice * (30.4368 / cycleDays)
    }

    /// Normalized cost per year in the subscription's own currency.
    var yearlyCost: Double {
        effectivePrice * (365.25 / cycleDays)
    }

    /// Whole calendar days from today until the next renewal (negative if overdue).
    var daysUntilRenewal: Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date.now)
        let renewal = calendar.startOfDay(for: nextRenewalDate)
        return calendar.dateComponents([.day], from: today, to: renewal).day ?? 0
    }

    /// Glanceable status text for rows and chips.
    var statusText: String {
        if isActiveTrial { return "Trial" }
        let days = daysUntilRenewal
        if days < 0 {
            return "Overdue"
        } else if days == 0 {
            return "Today"
        } else if days == 1 {
            return "Tomorrow"
        } else if days <= 7 {
            return "\(days) days"
        } else {
            return billingCycle.label
        }
    }
}
