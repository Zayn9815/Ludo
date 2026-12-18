import Foundation

public enum CosmeticRarity: String, Codable, Sendable, CaseIterable, Identifiable {
    case common
    case rare
    case epic
    case legendary
    case mythic

    public var id: String { rawValue }

    public var title: String { rawValue.uppercased() }

    public var shardCost: Int {
        switch self {
        case .common:    return 0
        case .rare:      return 3
        case .epic:      return 6
        case .legendary: return 10
        case .mythic:    return 15
        }
    }
}

public enum BoardSurfaceAcoustic: String, Codable, Sendable {
    case wood
    case marble
    case felt
}

public enum BoardTheme: String, Codable, Sendable, CaseIterable, Identifiable {
    case royalClassic
    case mughalMarble
    case mahoganyClub
    case obsidianNeon
    case imperialJade
    case desertSandstone

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .royalClassic:    return "Classic Carved Royal"
        case .mughalMarble:    return "Royal Mughal Marble"
        case .mahoganyClub:    return "Carved Mahogany Club"
        case .obsidianNeon:    return "Midnight Obsidian"
        case .imperialJade:    return "Imperial Jade & Gold"
        case .desertSandstone: return "Desert Sandstone"
        }
    }

    public var subtitle: String {
        switch self {
        case .royalClassic:    return "Carved honey teak & ivory"
        case .mughalMarble:    return "Makrana stone & pietra dura"
        case .mahoganyClub:    return "Burled wood & brass club"
        case .obsidianNeon:    return "Volcanic slate & gold inlay"
        case .imperialJade:    return "Celadon jade & gold scroll"
        case .desertSandstone: return "Carved Petra stone & copper"
        }
    }

    public var rarity: CosmeticRarity {
        switch self {
        case .royalClassic: return .common
        case .mahoganyClub, .desertSandstone: return .rare
        case .mughalMarble, .imperialJade: return .epic
        case .obsidianNeon: return .legendary
        }
    }

    public var assetName: String {
        switch self {
        case .royalClassic:    return "board_royal_classic"
        case .mughalMarble:    return "board_mughal_marble"
        case .mahoganyClub:    return "board_mahogany_club"
        case .obsidianNeon:    return "board_obsidian_neon"
        case .imperialJade:    return "board_imperial_jade"
        case .desertSandstone: return "board_desert_sandstone"
        }
    }

    public var thumbnailAssetName: String { "\(assetName)_thumb" }

    public var surfaceAcoustic: BoardSurfaceAcoustic {
        switch self {
        case .royalClassic: return .felt
        case .mughalMarble, .obsidianNeon, .imperialJade, .desertSandstone: return .marble
        case .mahoganyClub: return .wood
        }
    }
}

public enum DiceTheme: String, Codable, Sendable, CaseIterable, Identifiable {
    case ivoryPearl
    case royalGold24K
    case moltenObsidian
    case sapphireCrystal
    case damascusSteel
    case emeraldCasino

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .ivoryPearl:      return "Classic Ivory Pearl"
        case .royalGold24K:    return "24K Royal Gold"
        case .moltenObsidian:  return "Molten Obsidian"
        case .sapphireCrystal: return "Sapphire Crystal"
        case .damascusSteel:   return "Damascus Steel"
        case .emeraldCasino:   return "Emerald Casino"
        }
    }

    public var subtitle: String {
        switch self {
        case .ivoryPearl:      return "Crimson 1 & 4, dark pips"
        case .royalGold24K:    return "Brushed bullion & ruby inlay"
        case .moltenObsidian:  return "Volcanic basalt & ember pips"
        case .sapphireCrystal: return "Faceted sapphire & frost pips"
        case .damascusSteel:   return "Folded steel & gunmetal"
        case .emeraldCasino:   return "Glossy acrylic & pearl pips"
        }
    }

    public var rarity: CosmeticRarity {
        switch self {
        case .ivoryPearl: return .common
        case .emeraldCasino, .damascusSteel: return .rare
        case .sapphireCrystal: return .epic
        case .moltenObsidian: return .legendary
        case .royalGold24K: return .mythic
        }
    }
}

/// Slot 3: 3-Layer Dice Aura (`diceIdleBack`, `diceRollFront` 0.60s, `diceRollSixFront` 1.40s).
public enum DiceAuraTheme: String, Codable, Sendable, CaseIterable, Identifiable {
    case goldenHalo
    case moltenEmber
    case frostPrism
    case royalLightning
    case cosmicNova
    case none

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .goldenHalo:     return "Golden Royal Halo"
        case .moltenEmber:    return "Molten Dragon Fire"
        case .frostPrism:     return "Sapphire Frost Ring"
        case .royalLightning: return "Imperial Volt Surge"
        case .cosmicNova:     return "Mythic Amethyst Nova"
        case .none:           return "Minimal Clean"
        }
    }

    public var rarity: CosmeticRarity {
        switch self {
        case .none:           return .common
        case .goldenHalo:     return .rare
        case .frostPrism:     return .epic
        case .moltenEmber, .royalLightning: return .legendary
        case .cosmicNova:     return .mythic
        }
    }
}

/// Slot 4: Tokens / Soldiers.
public enum SoldierTheme: String, Codable, Sendable, CaseIterable, Identifiable {
    case classicPin
    case armoredKnight
    case royalCrownJewel
    case goldenLion
    case crystalPrism
    case chessKing

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .classicPin:      return "Classic Crown Disc"
        case .armoredKnight:   return "Armored Knight"
        case .royalCrownJewel: return "Royal Crown Jewel"
        case .goldenLion:      return "Golden Heraldic Lion"
        case .crystalPrism:    return "Floating Crystal Prism"
        case .chessKing:       return "Turned Chess King"
        }
    }

    public var subtitle: String {
        switch self {
        case .classicPin:      return "Glossy enamel & golden crown"
        case .armoredKnight:   return "Visored helm & dorsal crest"
        case .royalCrownJewel: return "Circlet arches & crown gem"
        case .goldenLion:      return "Sculpted royal mane & shield"
        case .crystalPrism:    return "Levitated prism & orbit rings"
        case .chessKing:       return "Staunton turned cross finial"
        }
    }

    public var rarity: CosmeticRarity {
        switch self {
        case .classicPin: return .common
        case .chessKing, .armoredKnight: return .rare
        case .crystalPrism: return .epic
        case .goldenLion: return .legendary
        case .royalCrownJewel: return .mythic
        }
    }
}

/// Slot 5: Token Kill FX.
public enum KillFXTheme: String, Codable, Sendable, CaseIterable, Identifiable {
    case royalBurst
    case swordSlash
    case dragonFlame
    case starlightNova
    case thunderStrike

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .royalBurst:    return "Royal Crown Burst"
        case .swordSlash:    return "Golden Saber Slash"
        case .dragonFlame:   return "Dragon Fire Blast"
        case .starlightNova: return "Starlight Supernova"
        case .thunderStrike: return "Zeus Thunder Impact"
        }
    }

    public var rarity: CosmeticRarity {
        switch self {
        case .royalBurst: return .common
        case .swordSlash: return .rare
        case .starlightNova: return .epic
        case .dragonFlame, .thunderStrike: return .legendary
        }
    }
}

/// Slot 6: Token Safe Star Shield FX.
public enum SafeFXTheme: String, Codable, Sendable, CaseIterable, Identifiable {
    case goldenStarPulse
    case aegisShield
    case lotusBloom
    case emeraldDome

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .goldenStarPulse: return "Golden Star Pulse"
        case .aegisShield:     return "Royal Aegis Barrier"
        case .lotusBloom:      return "Amethyst Lotus Bloom"
        case .emeraldDome:     return "Emerald Sanctuary"
        }
    }

    public var rarity: CosmeticRarity {
        switch self {
        case .goldenStarPulse: return .common
        case .aegisShield: return .rare
        case .lotusBloom: return .epic
        case .emeraldDome: return .legendary
        }
    }
}

/// Slot 7: Moving Pawn Trail FX.
public enum TrailFXTheme: String, Codable, Sendable, CaseIterable, Identifiable {
    case goldDust
    case cometArc
    case frostShards
    case emberRibbon
    case none

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .goldDust:    return "Royal Gold Dust"
        case .cometArc:    return "Starlight Comet"
        case .frostShards: return "Crystal Frost Trail"
        case .emberRibbon: return "Molten Ember Ribbon"
        case .none:        return "Classic Crisp"
        }
    }

    public var rarity: CosmeticRarity {
        switch self {
        case .none: return .common
        case .goldDust: return .rare
        case .cometArc, .frostShards: return .epic
        case .emberRibbon: return .legendary
        }
    }
}

/// Slot 8: Match Entry FX (`1.0 s` entryBack + entryFront crest).
public enum MatchEntryFXTheme: String, Codable, Sendable, CaseIterable, Identifiable {
    case royalBanner
    case goldenGate
    case imperialCrownfall
    case dragonAscent

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .royalBanner:       return "Royal Velvet Banner"
        case .goldenGate:        return "Golden Palace Gate"
        case .imperialCrownfall: return "Imperial Crownfall"
        case .dragonAscent:      return "Mythic Dragon Ascent"
        }
    }

    public var rarity: CosmeticRarity {
        switch self {
        case .royalBanner: return .common
        case .goldenGate: return .rare
        case .imperialCrownfall: return .epic
        case .dragonAscent: return .mythic
        }
    }
}

/// Profile Flair: Ornate Avatar Frames.
public enum ProfileFrameTheme: String, Codable, Sendable, CaseIterable, Identifiable {
    case classicGold
    case rubyCrown
    case sapphireDiamond
    case titanImperial

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .classicGold:     return "Royal Gold Laurel"
        case .rubyCrown:       return "Ruby Sovereign"
        case .sapphireDiamond: return "Diamond Citadel"
        case .titanImperial:   return "Titan Mythic Crest"
        }
    }

    public var rarity: CosmeticRarity {
        switch self {
        case .classicGold: return .common
        case .rubyCrown: return .rare
        case .sapphireDiamond: return .epic
        case .titanImperial: return .mythic
        }
    }
}

/// Cosmetic Fusion Workshop Recipes (`diceConfig` fusion craft pattern).
public struct CosmeticFusionRecipe: Sendable, Identifiable, Equatable {
    public let id: String
    public let resultTitle: String
    public let resultSlotLabel: String
    public let rarity: CosmeticRarity
    public let ingredientA: String
    public let ingredientB: String
    public let shardCost: Int
    public let coinCost: Int
    public let unlockedCosmeticId: String

    public static let all: [CosmeticFusionRecipe] = [
        CosmeticFusionRecipe(
            id: "fusion_cosmic_aura",
            resultTitle: "Mythic Amethyst Nova Aura",
            resultSlotLabel: "Dice Aura",
            rarity: .mythic,
            ingredientA: "Golden Halo",
            ingredientB: "Frost Prism",
            shardCost: 4,
            coinCost: 5_000,
            unlockedCosmeticId: "aura.\(DiceAuraTheme.cosmicNova.rawValue)"
        ),
        CosmeticFusionRecipe(
            id: "fusion_dragon_kill",
            resultTitle: "Dragon Fire Blast",
            resultSlotLabel: "Kill FX",
            rarity: .legendary,
            ingredientA: "Royal Burst",
            ingredientB: "Saber Slash",
            shardCost: 3,
            coinCost: 3_500,
            unlockedCosmeticId: "kill.\(KillFXTheme.dragonFlame.rawValue)"
        ),
        CosmeticFusionRecipe(
            id: "fusion_ember_trail",
            resultTitle: "Molten Ember Ribbon",
            resultSlotLabel: "Moving Trail",
            rarity: .legendary,
            ingredientA: "Gold Dust",
            ingredientB: "Starlight Comet",
            shardCost: 3,
            coinCost: 3_500,
            unlockedCosmeticId: "trail.\(TrailFXTheme.emberRibbon.rawValue)"
        ),
        CosmeticFusionRecipe(
            id: "fusion_titan_frame",
            resultTitle: "Titan Mythic Frame",
            resultSlotLabel: "Profile Frame",
            rarity: .mythic,
            ingredientA: "Ruby Sovereign",
            ingredientB: "Diamond Citadel",
            shardCost: 5,
            coinCost: 8_000,
            unlockedCosmeticId: "frame.\(ProfileFrameTheme.titanImperial.rawValue)"
        )
    ]
}

/// Complete 8-Slot Gameplay Cosmetics + Profile Frame loadout (backward-compatible Codable).
public struct EquippedCosmetics: Codable, Sendable, Equatable {
    public var board: BoardTheme
    public var dice: DiceTheme
    public var diceAura: DiceAuraTheme
    public var soldier: SoldierTheme
    public var killFX: KillFXTheme
    public var safeFX: SafeFXTheme
    public var trailFX: TrailFXTheme
    public var entryFX: MatchEntryFXTheme
    public var profileFrame: ProfileFrameTheme

    public init(
        board: BoardTheme = .royalClassic,
        dice: DiceTheme = .ivoryPearl,
        diceAura: DiceAuraTheme = .goldenHalo,
        soldier: SoldierTheme = .classicPin,
        killFX: KillFXTheme = .royalBurst,
        safeFX: SafeFXTheme = .goldenStarPulse,
        trailFX: TrailFXTheme = .goldDust,
        entryFX: MatchEntryFXTheme = .royalBanner,
        profileFrame: ProfileFrameTheme = .classicGold
    ) {
        self.board = board
        self.dice = dice
        self.diceAura = diceAura
        self.soldier = soldier
        self.killFX = killFX
        self.safeFX = safeFX
        self.trailFX = trailFX
        self.entryFX = entryFX
        self.profileFrame = profileFrame
    }

    private enum CodingKeys: String, CodingKey {
        case board, dice, diceAura, soldier, killFX, safeFX, trailFX, entryFX, profileFrame
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.board = try c.decodeIfPresent(BoardTheme.self, forKey: .board) ?? .royalClassic
        self.dice = try c.decodeIfPresent(DiceTheme.self, forKey: .dice) ?? .ivoryPearl
        self.diceAura = try c.decodeIfPresent(DiceAuraTheme.self, forKey: .diceAura) ?? .goldenHalo
        self.soldier = try c.decodeIfPresent(SoldierTheme.self, forKey: .soldier) ?? .classicPin
        self.killFX = try c.decodeIfPresent(KillFXTheme.self, forKey: .killFX) ?? .royalBurst
        self.safeFX = try c.decodeIfPresent(SafeFXTheme.self, forKey: .safeFX) ?? .goldenStarPulse
        self.trailFX = try c.decodeIfPresent(TrailFXTheme.self, forKey: .trailFX) ?? .goldDust
        self.entryFX = try c.decodeIfPresent(MatchEntryFXTheme.self, forKey: .entryFX) ?? .royalBanner
        self.profileFrame = try c.decodeIfPresent(ProfileFrameTheme.self, forKey: .profileFrame) ?? .classicGold
    }
}
