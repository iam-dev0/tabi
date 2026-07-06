import Foundation

/// Plain-value, `Codable` mirror of the `Subscription` `@Model`.
///
/// Used by `ExportService` (JSON) and the import pipeline. Enums are stored as
/// their `String` raw values so the DTO stays free of SwiftData and remains a
/// stable on-disk format. `init(_:)` snapshots a live model; `makeModel()`
/// rebuilds a fresh model from the DTO.
struct SubscriptionDTO: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var price: Double
    var currencyCode: String
    var billingCycleRaw: String
    var customBillingIntervalDays: Int
    var startDate: Date
    var nextRenewalDate: Date
    var categoryRaw: String
    var iconTypeRaw: String
    var iconName: String
    var iconURLString: String?
    var iconBackgroundHex: String
    var reminderEnabled: Bool
    var reminderOffsetDays: Int
    var notes: String
    var isArchived: Bool
    var createdAt: Date
    var updatedAt: Date

    // MARK: - Codable keys (friendly but simple)

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case price
        case currencyCode = "currency"
        case billingCycleRaw = "billingCycle"
        case customBillingIntervalDays = "customIntervalDays"
        case startDate
        case nextRenewalDate
        case categoryRaw = "category"
        case iconTypeRaw = "iconType"
        case iconName
        case iconURLString = "iconURL"
        case iconBackgroundHex = "iconBackground"
        case reminderEnabled
        case reminderOffsetDays
        case notes
        case isArchived
        case createdAt
        case updatedAt
    }

    // MARK: - Memberwise init

    init(
        id: UUID = UUID(),
        name: String = "",
        price: Double = 0,
        currencyCode: String = "USD",
        billingCycleRaw: String = BillingCycle.monthly.rawValue,
        customBillingIntervalDays: Int = 30,
        startDate: Date = .now,
        nextRenewalDate: Date = .now,
        categoryRaw: String = SubscriptionCategory.other.rawValue,
        iconTypeRaw: String = IconType.symbol.rawValue,
        iconName: String = "square.grid.2x2.fill",
        iconURLString: String? = nil,
        iconBackgroundHex: String = "#5B6CFF",
        reminderEnabled: Bool = true,
        reminderOffsetDays: Int = 1,
        notes: String = "",
        isArchived: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now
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
    }

    // MARK: - Resilient decoding (tolerates partial / legacy payloads)

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        price = (try? c.decode(Double.self, forKey: .price)) ?? 0
        currencyCode = (try? c.decode(String.self, forKey: .currencyCode)) ?? "USD"
        billingCycleRaw = (try? c.decode(String.self, forKey: .billingCycleRaw)) ?? BillingCycle.monthly.rawValue
        customBillingIntervalDays = (try? c.decode(Int.self, forKey: .customBillingIntervalDays)) ?? 30
        startDate = (try? c.decode(Date.self, forKey: .startDate)) ?? .now
        nextRenewalDate = (try? c.decode(Date.self, forKey: .nextRenewalDate)) ?? .now
        categoryRaw = (try? c.decode(String.self, forKey: .categoryRaw)) ?? SubscriptionCategory.other.rawValue
        iconTypeRaw = (try? c.decode(String.self, forKey: .iconTypeRaw)) ?? IconType.symbol.rawValue
        iconName = (try? c.decode(String.self, forKey: .iconName)) ?? "square.grid.2x2.fill"
        iconURLString = try? c.decodeIfPresent(String.self, forKey: .iconURLString)
        iconBackgroundHex = (try? c.decode(String.self, forKey: .iconBackgroundHex)) ?? "#5B6CFF"
        reminderEnabled = (try? c.decode(Bool.self, forKey: .reminderEnabled)) ?? true
        reminderOffsetDays = (try? c.decode(Int.self, forKey: .reminderOffsetDays)) ?? 1
        notes = (try? c.decode(String.self, forKey: .notes)) ?? ""
        isArchived = (try? c.decode(Bool.self, forKey: .isArchived)) ?? false
        createdAt = (try? c.decode(Date.self, forKey: .createdAt)) ?? .now
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? .now
    }

    // MARK: - From model

    init(_ model: Subscription) {
        self.id = model.id
        self.name = model.name
        self.price = model.price
        self.currencyCode = model.currencyCode
        self.billingCycleRaw = model.billingCycleRaw
        self.customBillingIntervalDays = model.customBillingIntervalDays
        self.startDate = model.startDate
        self.nextRenewalDate = model.nextRenewalDate
        self.categoryRaw = model.categoryRaw
        self.iconTypeRaw = model.iconTypeRaw
        self.iconName = model.iconName
        self.iconURLString = model.iconURLString
        self.iconBackgroundHex = model.iconBackgroundHex
        self.reminderEnabled = model.reminderEnabled
        self.reminderOffsetDays = model.reminderOffsetDays
        self.notes = model.notes
        self.isArchived = model.isArchived
        self.createdAt = model.createdAt
        self.updatedAt = model.updatedAt
    }

    // MARK: - To model

    func makeModel() -> Subscription {
        Subscription(
            id: id,
            name: name,
            price: price,
            currencyCode: currencyCode,
            billingCycleRaw: billingCycleRaw,
            customBillingIntervalDays: customBillingIntervalDays,
            startDate: startDate,
            nextRenewalDate: nextRenewalDate,
            categoryRaw: categoryRaw,
            iconTypeRaw: iconTypeRaw,
            iconName: iconName,
            iconURLString: iconURLString,
            iconBackgroundHex: iconBackgroundHex,
            reminderEnabled: reminderEnabled,
            reminderOffsetDays: reminderOffsetDays,
            notes: notes,
            isArchived: isArchived,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}
