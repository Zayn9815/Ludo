import Foundation

/// The four clockwise player seats on the 15x15 Ludo board.
/// Seat 0 (Red): Bottom-Left, Seat 1 (Green): Top-Left,
/// Seat 2 (Yellow): Top-Right, Seat 3 (Blue): Bottom-Right.
public enum Seat: Int, CaseIterable, Codable, Sendable, Hashable, Identifiable {
    case red = 0
    case green = 1
    case yellow = 2
    case blue = 3

    public var id: Int { rawValue }

    /// Global 0-based start square index on the 52-square outer loop.
    public var startOffset: Int { rawValue * 13 }

    /// Diagonal partner in 2v2 Team Up (Red <-> Yellow, Green <-> Blue).
    public var teammate: Seat {
        Seat(rawValue: (rawValue + 2) % 4) ?? .red
    }

    /// Team index in 2v2 mode (0 for Red/Yellow, 1 for Green/Blue).
    public var teamIndex: Int {
        rawValue % 2
    }

    /// Next clockwise seat around the board.
    public var nextClockwise: Seat {
        Seat(rawValue: (rawValue + 1) % 4) ?? .red
    }

    public var defaultName: String {
        switch self {
        case .red: return "Red"
        case .green: return "Green"
        case .yellow: return "Yellow"
        case .blue: return "Blue"
        }
    }
}

/// Exact 0-based grid coordinate on the 15x15 board (`row` top-to-bottom 0...14, `col` left-to-right 0...14).
public struct GridCoord: Hashable, Codable, Sendable {
    public let row: Int
    public let col: Int

    public init(row: Int, col: Int) {
        self.row = row
        self.col = col
    }

    /// Exact normalized tile center in `[0, 1] x [0, 1]` matching both the 2048x2048 CoreGraphics compositor
    /// and the 3D RealityKit board plane UV mapping.
    public var normalizedCenter: NormalizedPoint {
        NormalizedPoint(
            u: (Double(col) + 0.5) / 15.0,
            v: (Double(row) + 0.5) / 15.0
        )
    }
}

/// Normalized board point in `[0, 1] x [0, 1]` where `(0, 0)` is top-left and `(1, 1)` is bottom-right.
public struct NormalizedPoint: Hashable, Codable, Sendable {
    public let u: Double
    public let v: Double

    public init(u: Double, v: Double) {
        self.u = u
        self.v = v
    }

    public func offset(du: Double, dv: Double) -> NormalizedPoint {
        NormalizedPoint(u: u + du, v: v + dv)
    }
}

/// Placement offset for side-by-side mini-grouping when multiple pawns share a square.
public struct MiniGroupPlacement: Hashable, Sendable {
    public let du: Double
    public let dv: Double
    public let scale: Double

    public init(du: Double, dv: Double, scale: Double) {
        self.du = du
        self.dv = dv
        self.scale = scale
    }
}

/// Type-safe representation of a pawn's location on the board.
/// Keeps Quick capture-gate outer-loop wrap square `51` (`(startOffset + 51) % 52`) strictly distinct
/// from colored Home Stretch `step = 51...55`.
public enum PawnLocation: Codable, Sendable, Hashable {
    /// Waiting in the corner Base Yard (`step = -1`).
    case base
    /// On the 52-square outer loop.
    /// `offsetFromStart` is `0...50` during normal play, and may take `51` (global `(startOffset + 51) % 52`)
    /// only while looping clockwise on the outer track under Quick Capture-Gate mode before earning a capture.
    case outerTrack(offsetFromStart: Int)
    /// Inside the 5 colored Home Stretch squares (`laneIndex` 0...4 corresponding to `step = 51...55`).
    case homeStretch(laneIndex: Int)
    /// Finished in the Center Home Crown triangle (`step = 56`).
    case finished

    public var isInBase: Bool {
        if case .base = self { return true }
        return false
    }

    public var isOnOuterTrack: Bool {
        if case .outerTrack = self { return true }
        return false
    }

    public var isInHomeStretch: Bool {
        if case .homeStretch = self { return true }
        return false
    }

    public var isFinished: Bool {
        if case .finished = self { return true }
        return false
    }

    /// Outer-track offset `0...51` when on the outer loop; `nil` otherwise.
    public var outerTrackOffset: Int? {
        if case .outerTrack(let offset) = self { return offset }
        return nil
    }

    /// True specifically when sitting on the 52nd outer wrap square (`(startOffset + 51) % 52`)
    /// during Quick Capture-Gate looping.
    public var isOnOuterWrapSquare: Bool {
        if case .outerTrack(let offset) = self { return offset == 51 }
        return false
    }

    /// Canonical progress step `-1...56`.
    /// Note: `.outerTrack(51)` reports `50` for progress ranking while remaining type-distinct from `.homeStretch(0)` (`51`).
    public var canonicalStep: Int {
        switch self {
        case .base:
            return -1
        case .outerTrack(let offset):
            return min(offset, 50)
        case .homeStretch(let laneIndex):
            return 51 + laneIndex
        case .finished:
            return 56
        }
    }
}

/// Cross-arm shortcut bridge for Authentic Ludo Star Arrow Mode.
/// Each shortcut jumps 10 outer-track steps straight across a 3-column arm without ever crossing a 6x6 Corner Yard, Start square, or Star square.
public struct ArrowShortcut: Hashable, Codable, Sendable, Identifiable {
    public let ownerSeat: Seat
    public let tailGlobal: Int
    public let headGlobal: Int
    public let jumpDistance: Int

    public var id: Int { tailGlobal }

    public init(ownerSeat: Seat, tailGlobal: Int, headGlobal: Int, jumpDistance: Int = 10) {
        self.ownerSeat = ownerSeat
        self.tailGlobal = tailGlobal
        self.headGlobal = headGlobal
        self.jumpDistance = jumpDistance
    }
}

/// Authoritative 0-based 15x15 Ludo board geometry shared by logic, texture compositing, and 3D rendering.
public enum BoardMath {
    public static let gridDimension: Int = 15
    public static let outerTrackCount: Int = 52
    public static let homeStretchLength: Int = 5
    public static let homeFinishStep: Int = 56

    /// Start squares for Seats 0, 1, 2, 3.
    public static let startGlobalIndices: Set<Int> = [0, 13, 26, 39]

    /// Star Safe Squares with exact 90-degree rotational symmetry.
    public static let starGlobalIndices: Set<Int> = [8, 21, 34, 47]

    /// All 8 Safe Squares (4 colored Starts + 4 Stars).
    public static let safeGlobalIndices: Set<Int> = startGlobalIndices.union(starGlobalIndices)

    /// Exact cross-arm Arrow Mode shortcut bridges (`6->16`, `19->29`, `32->42`, `45->3`, `jumpDistance = 10`).
    public static let arrowShortcuts: [ArrowShortcut] = Seat.allCases.map { seat in
        ArrowShortcut(
            ownerSeat: seat,
            tailGlobal: (seat.startOffset + 6) % outerTrackCount,
            headGlobal: (seat.startOffset + 16) % outerTrackCount,
            jumpDistance: 10
        )
    }

    /// Returns the Arrow Mode shortcut originating at `tailGlobal`, or `nil` if none starts there.
    public static func arrowShortcut(atTailGlobal globalIndex: Int) -> ArrowShortcut? {
        let normalized = ((globalIndex % outerTrackCount) + outerTrackCount) % outerTrackCount
        return arrowShortcuts.first { $0.tailGlobal == normalized }
    }

    /// Outer-loop turning square (`offsetFromStart == 50`) right outside `seat`'s colored Home Stretch entrance.
    public static func homeTurnGlobalIndex(for seat: Seat) -> Int {
        globalTrackIndex(for: seat, offsetFromStart: 50)
    }

    /// Exact 52 clockwise outer-loop squares (`0...51`, 13 per arm).
    public static let outerTrackCoords: [GridCoord] = [
        // Arm 0 (Red Start -> Left arm bottom)
        GridCoord(row: 13, col: 6), // 0  - Red Start (Safe)
        GridCoord(row: 12, col: 6), // 1
        GridCoord(row: 11, col: 6), // 2
        GridCoord(row: 10, col: 6), // 3
        GridCoord(row: 9, col: 6),  // 4
        GridCoord(row: 8, col: 5),  // 5
        GridCoord(row: 8, col: 4),  // 6
        GridCoord(row: 8, col: 3),  // 7
        GridCoord(row: 8, col: 2),  // 8  - Star (Safe)
        GridCoord(row: 8, col: 1),  // 9
        GridCoord(row: 8, col: 0),  // 10
        GridCoord(row: 7, col: 0),  // 11 - Green Home Turn
        GridCoord(row: 6, col: 0),  // 12 - Green Wrap Pre-Start

        // Arm 1 (Green Start -> Top arm left)
        GridCoord(row: 6, col: 1),  // 13 - Green Start (Safe)
        GridCoord(row: 6, col: 2),  // 14
        GridCoord(row: 6, col: 3),  // 15
        GridCoord(row: 6, col: 4),  // 16
        GridCoord(row: 6, col: 5),  // 17
        GridCoord(row: 5, col: 6),  // 18
        GridCoord(row: 4, col: 6),  // 19
        GridCoord(row: 3, col: 6),  // 20
        GridCoord(row: 2, col: 6),  // 21 - Star (Safe)
        GridCoord(row: 1, col: 6),  // 22
        GridCoord(row: 0, col: 6),  // 23
        GridCoord(row: 0, col: 7),  // 24 - Yellow Home Turn
        GridCoord(row: 0, col: 8),  // 25 - Yellow Wrap Pre-Start

        // Arm 2 (Yellow Start -> Right arm top)
        GridCoord(row: 1, col: 8),  // 26 - Yellow Start (Safe)
        GridCoord(row: 2, col: 8),  // 27
        GridCoord(row: 3, col: 8),  // 28
        GridCoord(row: 4, col: 8),  // 29
        GridCoord(row: 5, col: 8),  // 30
        GridCoord(row: 6, col: 9),  // 31
        GridCoord(row: 6, col: 10), // 32
        GridCoord(row: 6, col: 11), // 33
        GridCoord(row: 6, col: 12), // 34 - Star (Safe)
        GridCoord(row: 6, col: 13), // 35
        GridCoord(row: 6, col: 14), // 36
        GridCoord(row: 7, col: 14), // 37 - Blue Home Turn
        GridCoord(row: 8, col: 14), // 38 - Blue Wrap Pre-Start

        // Arm 3 (Blue Start -> Bottom arm right)
        GridCoord(row: 8, col: 13), // 39 - Blue Start (Safe)
        GridCoord(row: 8, col: 12), // 40
        GridCoord(row: 8, col: 11), // 41
        GridCoord(row: 8, col: 10), // 42
        GridCoord(row: 8, col: 9),  // 43
        GridCoord(row: 9, col: 8),  // 44
        GridCoord(row: 10, col: 8), // 45
        GridCoord(row: 11, col: 8), // 46
        GridCoord(row: 12, col: 8), // 47 - Star (Safe)
        GridCoord(row: 13, col: 8), // 48
        GridCoord(row: 14, col: 8), // 49
        GridCoord(row: 14, col: 7), // 50 - Red Home Turn
        GridCoord(row: 14, col: 6)  // 51 - Red Wrap Pre-Start
    ]

    /// Five Home Stretch squares (`laneIndex 0...4` -> `step 51...55`) per seat.
    public static func homeStretchCoords(for seat: Seat) -> [GridCoord] {
        switch seat {
        case .red:
            return (0..<5).map { GridCoord(row: 13 - $0, col: 7) }
        case .green:
            return (0..<5).map { GridCoord(row: 7, col: 1 + $0) }
        case .yellow:
            return (0..<5).map { GridCoord(row: 1 + $0, col: 7) }
        case .blue:
            return (0..<5).map { GridCoord(row: 7, col: 13 - $0) }
        }
    }

    /// Global outer-track square index (`0...51`) for a seat and outer offset (`0...51`).
    public static func globalTrackIndex(for seat: Seat, offsetFromStart: Int) -> Int {
        let wrapped = ((offsetFromStart % outerTrackCount) + outerTrackCount) % outerTrackCount
        return (seat.startOffset + wrapped) % outerTrackCount
    }

    /// Global outer-track square index for a pawn location, or `nil` if in Base, Home Stretch, or Finished.
    public static func globalTrackIndex(for seat: Seat, location: PawnLocation) -> Int? {
        guard case .outerTrack(let offset) = location else { return nil }
        return globalTrackIndex(for: seat, offsetFromStart: offset)
    }

    /// Returns true if `globalIndex` is one of the 8 Safe Squares (Starts `0,13,26,39` or Stars `8,21,34,47`).
    public static func isSafeGlobalIndex(_ globalIndex: Int) -> Bool {
        safeGlobalIndices.contains(((globalIndex % outerTrackCount) + outerTrackCount) % outerTrackCount)
    }

    /// Returns true if `globalIndex` is one of the 4 Star Safe Squares (`8, 21, 34, 47`).
    public static func isStarGlobalIndex(_ globalIndex: Int) -> Bool {
        starGlobalIndices.contains(((globalIndex % outerTrackCount) + outerTrackCount) % outerTrackCount)
    }

    /// Clockwise distance (`0...51`) from `fromGlobal` to `toGlobal` along the 52-square outer track.
    public static func clockwiseDistance(from fromGlobal: Int, to toGlobal: Int) -> Int {
        ((toGlobal - fromGlobal) % outerTrackCount + outerTrackCount) % outerTrackCount
    }

    /// Exact normalized Base Yard circular slot positions (`slotIndex 0...3`) inside each 6x6 corner yard.
    public static func baseSlotNormalized(for seat: Seat, slotIndex: Int) -> NormalizedPoint {
        let clamped = max(0, min(3, slotIndex))
        let localRow: Double = (clamped < 2) ? 1.85 : 4.15
        let localCol: Double = (clamped % 2 == 0) ? 1.85 : 4.15
        let originRow: Double
        let originCol: Double
        switch seat {
        case .red:
            originRow = 9.0
            originCol = 0.0
        case .green:
            originRow = 0.0
            originCol = 0.0
        case .yellow:
            originRow = 0.0
            originCol = 9.0
        case .blue:
            originRow = 9.0
            originCol = 9.0
        }
        return NormalizedPoint(
            u: (originCol + localCol) / 15.0,
            v: (originRow + localRow) / 15.0
        )
    }

    /// Exact normalized finished-pawn resting position inside the seat's Center Home Crown triangle.
    public static func finishedSlotNormalized(for seat: Seat, slotIndex: Int) -> NormalizedPoint {
        let clamped = max(0, min(3, slotIndex))
        let spread: [Double] = [-0.55, -0.18, 0.18, 0.55]
        let tangential = spread[clamped]
        switch seat {
        case .red:
            return NormalizedPoint(u: (7.5 + tangential) / 15.0, v: 8.42 / 15.0)
        case .green:
            return NormalizedPoint(u: 6.58 / 15.0, v: (7.5 + tangential) / 15.0)
        case .yellow:
            return NormalizedPoint(u: (7.5 + tangential) / 15.0, v: 6.58 / 15.0)
        case .blue:
            return NormalizedPoint(u: 8.42 / 15.0, v: (7.5 + tangential) / 15.0)
        }
    }

    /// Exact normalized position for any pawn state on the 15x15 board.
    public static func normalizedPosition(for seat: Seat, location: PawnLocation, slotIndex: Int) -> NormalizedPoint {
        switch location {
        case .base:
            return baseSlotNormalized(for: seat, slotIndex: slotIndex)
        case .outerTrack(let offset):
            let global = globalTrackIndex(for: seat, offsetFromStart: offset)
            return outerTrackCoords[global].normalizedCenter
        case .homeStretch(let laneIndex):
            let clamped = max(0, min(4, laneIndex))
            return homeStretchCoords(for: seat)[clamped].normalizedCenter
        case .finished:
            return finishedSlotNormalized(for: seat, slotIndex: slotIndex)
        }
    }

    /// Clean side-by-side mini-grouping offsets when 2+ pawns occupy the same board tile.
    public static func miniGroupPlacement(indexInGroup: Int, groupCount: Int) -> MiniGroupPlacement {
        guard groupCount > 1 else {
            return MiniGroupPlacement(du: 0, dv: 0, scale: 1.0)
        }
        let tile = 1.0 / 15.0
        let clampedIndex = max(0, min(groupCount - 1, indexInGroup))
        switch groupCount {
        case 2:
            let dx = (clampedIndex == 0 ? -0.22 : 0.22) * tile
            return MiniGroupPlacement(du: dx, dv: 0, scale: 0.78)
        case 3:
            let offsets: [(Double, Double)] = [
                (-0.22, 0.16),
                (0.22, 0.16),
                (0.0, -0.20)
            ]
            let (ox, oy) = offsets[clampedIndex]
            return MiniGroupPlacement(du: ox * tile, dv: oy * tile, scale: 0.70)
        default:
            let col = clampedIndex % 2
            let row = (clampedIndex / 2) % 2
            let ox = (col == 0 ? -0.22 : 0.22) * tile
            let oy = (row == 0 ? -0.22 : 0.22) * tile
            return MiniGroupPlacement(du: ox, dv: oy, scale: 0.64)
        }
    }
}
