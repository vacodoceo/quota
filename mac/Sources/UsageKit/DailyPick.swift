import Foundation

/// Picks one of `count` options per day. It looks random but goes through all of them before repeating.
public enum DailyPick {
    public static func index(on date: Date, count: Int, calendar: Calendar = .current) -> Int {
        guard count > 1, let day = calendar.ordinality(of: .day, in: .era, for: date) else { return 0 }
        let (round, position) = day.quotientAndRemainder(dividingBy: count)
        var order = shuffled(count, seed: round)
        if count > 2, order[0] == shuffled(count, seed: round - 1)[count - 1] { order.swapAt(0, 1) }
        return order[position]
    }

    private static func shuffled(_ count: Int, seed: Int) -> [Int] {
        var generator = SplitMix(state: UInt64(bitPattern: Int64(seed)))
        return Array(0..<count).shuffled(using: &generator)
    }
}

/// The system's generator can't be seeded, and the pick must stay the same all day.
private struct SplitMix: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
