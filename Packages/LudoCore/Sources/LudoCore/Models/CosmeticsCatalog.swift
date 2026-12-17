import Foundation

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
        case .royalClassic: return "Classic Ludo Star Royal"
        case .mughalMarble: return "Royal Mughal Inlaid Marble"
        case .mahoganyClub: return "Carved Mahogany Club"
        case .obsidianNeon: return "Midnight Obsidian Neon"
        case .imperialJade: return "Imperial Jade & Gold"
        case .desertSandstone: return "Desert Sandstone & Copper"
        }
    }

    public var subtitle: String {
        switch self {
        case .royalClassic: return "Gilded lapis royal board"
        case .mughalMarble: return "Makrana stone & pietra dura"
        case .mahoganyClub: return "Burled wood & brass club"
        case .obsidianNeon: return "Volcanic slate & subtle circuit"
        case .imperialJade: return "Celadon jade & gold scroll"
        case .desertSandstone: return "Carved Petra stone & copper"
        }
    }

    public var assetName: String {
        switch self {
        case .royalClassic: return "board_royal_classic"
        case .mughalMarble: return "board_mughal_marble"
        case .mahoganyClub: return "board_mahogany_club"
        case .obsidianNeon: return "board_obsidian_neon"
        case .imperialJade: return "board_imperial_jade"
        case .desertSandstone: return "board_desert_sandstone"
        }
    }

    public var thumbnailAssetName: String {
        "\(assetName)_thumb"
    }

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
        case .ivoryPearl: return "Classic Ivory Pearl"
        case .royalGold24K: return "24K Royal Gold"
        case .moltenObsidian: return "Molten Obsidian"
        case .sapphireCrystal: return "Sapphire Crystal Glass"
        case .damascusSteel: return "Damascus Brushed Steel"
        case .emeraldCasino: return "Emerald Casino Acrylic"
        }
    }

    public var subtitle: String {
        switch self {
        case .ivoryPearl: return "Crimson 1 & 4, obsidian pips"
        case .royalGold24K: return "Brushed bullion & ruby inlay"
        case .moltenObsidian: return "Volcanic basalt & ember pips"
        case .sapphireCrystal: return "Faceted sapphire & frost pips"
        case .damascusSteel: return "Folded steel & etched gunmetal"
        case .emeraldCasino: return "Glossy casino acrylic & white"
        }
    }
}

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
        case .classicPin: return "Classic Glossy Ludo Pin"
        case .armoredKnight: return "Armored Knight"
        case .royalCrownJewel: return "Royal Crown Jewel"
        case .goldenLion: return "Golden Heraldic Lion"
        case .crystalPrism: return "Floating Crystal Prism"
        case .chessKing: return "Turned Chess King"
        }
    }

    public var subtitle: String {
        switch self {
        case .classicPin: return "Lathe-turned enamel & gold collar"
        case .armoredKnight: return "Visored helm & dorsal crest"
        case .royalCrownJewel: return "Circlet arches & faceted crown gem"
        case .goldenLion: return "Sculpted royal mane & shield plinth"
        case .crystalPrism: return "Levitated prism & orbiting rings"
        case .chessKing: return "Staunton turned stem & cross finial"
        }
    }
}

public struct EquippedCosmetics: Codable, Sendable, Equatable {
    public var board: BoardTheme
    public var dice: DiceTheme
    public var soldier: SoldierTheme

    public init(
        board: BoardTheme = .royalClassic,
        dice: DiceTheme = .ivoryPearl,
        soldier: SoldierTheme = .classicPin
    ) {
        self.board = board
        self.dice = dice
        self.soldier = soldier
    }
}
