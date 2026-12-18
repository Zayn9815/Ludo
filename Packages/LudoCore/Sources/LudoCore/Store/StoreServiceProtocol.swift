import Foundation

public enum StoreProductKind: String, Codable, Sendable, CaseIterable {
    case coinBundle
    case gemBundle
    case vipKnightPass
    case vipKingPass
    case seasonPassPremium
    case chestInstantOpen
    case superEmojiPack
    case specialUndoPack
    case cosmeticUnlock
}

public struct StoreProduct: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let kind: StoreProductKind
    public let title: String
    public let subtitle: String
    public let referencePriceLabel: String
    public let badgeText: String?
    public let grantCoins: Int
    public let grantGems: Int
    public let grantNormalUndos: Int
    public let grantHighUndos: Int
    public let grantLowUndos: Int
    public let grantCosmeticId: String?
    public let grantPassId: String?

    public init(
        id: String,
        kind: StoreProductKind,
        title: String,
        subtitle: String,
        referencePriceLabel: String,
        badgeText: String? = nil,
        grantCoins: Int = 0,
        grantGems: Int = 0,
        grantNormalUndos: Int = 0,
        grantHighUndos: Int = 0,
        grantLowUndos: Int = 0,
        grantCosmeticId: String? = nil,
        grantPassId: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.referencePriceLabel = referencePriceLabel
        self.badgeText = badgeText
        self.grantCoins = grantCoins
        self.grantGems = grantGems
        self.grantNormalUndos = grantNormalUndos
        self.grantHighUndos = grantHighUndos
        self.grantLowUndos = grantLowUndos
        self.grantCosmeticId = grantCosmeticId
        self.grantPassId = grantPassId
    }
}

public struct StorePurchaseReceipt: Codable, Sendable, Equatable {
    public let productId: String
    public let transactionId: String
    public let isPreviewGrant: Bool
    public let purchasedAt: Date

    public init(productId: String, transactionId: String, isPreviewGrant: Bool, purchasedAt: Date = Date()) {
        self.productId = productId
        self.transactionId = transactionId
        self.isPreviewGrant = isPreviewGrant
        self.purchasedAt = purchasedAt
    }
}

/// Pluggable Store / IAP service protocol.
/// v1 uses `FreePreviewStoreService` (grants every bundle, VIP pass, Season Pass, Chest Skip, and Cosmetic
/// immediately for `$0` so everything can be inspected and tested frictionlessly).
/// v2 swaps in `ServerStoreKitService` (StoreKit 2 + Cloud Run receipt validation) with zero UI rewrites.
public protocol StoreServiceProtocol: Sendable {
    var isFreePreviewMode: Bool { get }
    func catalog() async -> [StoreProduct]
    func purchase(_ product: StoreProduct) async throws -> StorePurchaseReceipt
    func restorePurchases() async throws -> [StorePurchaseReceipt]
}

public struct FreePreviewStoreService: StoreServiceProtocol {
    public let isFreePreviewMode: Bool = true

    public init() {}

    public static let defaultCatalog: [StoreProduct] = [
        // VIP & Season Passes
        StoreProduct(
            id: "pass.vip.knight",
            kind: .vipKnightPass,
            title: "VIP KNIGHT PASS",
            subtitle: "+20% Match Coins • Exclusive Frame • Daily Undos",
            referencePriceLabel: "$4.99",
            badgeText: "POPULAR",
            grantCoins: 25_000,
            grantGems: 250,
            grantNormalUndos: 15,
            grantPassId: "vip_knight"
        ),
        StoreProduct(
            id: "pass.vip.king",
            kind: .vipKingPass,
            title: "VIP KING PASS",
            subtitle: "+50% Match Coins • Golden Aura • 2x Chest Speed",
            referencePriceLabel: "$14.99",
            badgeText: "BEST VALUE",
            grantCoins: 100_000,
            grantGems: 1_000,
            grantNormalUndos: 30,
            grantHighUndos: 15,
            grantLowUndos: 15,
            grantPassId: "vip_king"
        ),
        StoreProduct(
            id: "pass.season.elite",
            kind: .seasonPassPremium,
            title: "ROYAL SEASON PASS",
            subtitle: "Unlock All 30 Elite Tiers + Dragon Vault",
            referencePriceLabel: "$9.99",
            badgeText: "SEASON 1",
            grantCoins: 50_000,
            grantGems: 400,
            grantPassId: "season_1_elite"
        ),
        // Coin Vaults
        StoreProduct(
            id: "coins.pouch",
            kind: .coinBundle,
            title: "ROYAL COIN POUCH",
            subtitle: "25,000 Gold Coins",
            referencePriceLabel: "$1.99",
            grantCoins: 25_000
        ),
        StoreProduct(
            id: "coins.chest",
            kind: .coinBundle,
            title: "TREASURY CHEST",
            subtitle: "150,000 Gold Coins + 50 Gems",
            referencePriceLabel: "$6.99",
            badgeText: "HOT",
            grantCoins: 150_000,
            grantGems: 50
        ),
        StoreProduct(
            id: "coins.imperial",
            kind: .coinBundle,
            title: "IMPERIAL VAULT",
            subtitle: "1,000,000 Gold Coins + 300 Gems",
            referencePriceLabel: "$24.99",
            badgeText: "MEGA",
            grantCoins: 1_000_000,
            grantGems: 300
        ),
        // Gem Packs
        StoreProduct(
            id: "gems.handful",
            kind: .gemBundle,
            title: "EMERALD CLUSTER",
            subtitle: "200 Royal Gems",
            referencePriceLabel: "$2.99",
            grantGems: 200
        ),
        StoreProduct(
            id: "gems.crown",
            kind: .gemBundle,
            title: "CROWN JEWEL CACHE",
            subtitle: "1,500 Royal Gems",
            referencePriceLabel: "$14.99",
            badgeText: "2X BONUS",
            grantGems: 1_500
        ),
        // Power-Ups & Social Packs
        StoreProduct(
            id: "pack.special.undo",
            kind: .specialUndoPack,
            title: "MASTER UNDO BUNDLE",
            subtitle: "20 Normal + 15 High (4-6) + 15 Low (1-3) Cards",
            referencePriceLabel: "$3.99",
            badgeText: "CLUTCH",
            grantNormalUndos: 20,
            grantHighUndos: 15,
            grantLowUndos: 15
        ),
        StoreProduct(
            id: "pack.super.emojis",
            kind: .superEmojiPack,
            title: "SUPER REACTIONS PACK",
            subtitle: "Unlock All 8 Animated 2.5s Super Emojis",
            referencePriceLabel: "$2.99",
            badgeText: "ANIMATED",
            grantPassId: "super_emojis_all"
        ),
        StoreProduct(
            id: "utility.chest.skip",
            kind: .chestInstantOpen,
            title: "INSTANT CHEST KEY",
            subtitle: "Open Any Locked Chest Immediately",
            referencePriceLabel: "$0.99",
            grantGems: 25
        )
    ]

    public func catalog() async -> [StoreProduct] {
        Self.defaultCatalog
    }

    public func purchase(_ product: StoreProduct) async throws -> StorePurchaseReceipt {
        StorePurchaseReceipt(
            productId: product.id,
            transactionId: "preview-\(UUID().uuidString.prefix(12))",
            isPreviewGrant: true,
            purchasedAt: Date()
        )
    }

    public func restorePurchases() async throws -> [StorePurchaseReceipt] {
        []
    }
}
