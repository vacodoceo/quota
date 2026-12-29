import SwiftUI
import UsageKit

enum BuddyStyle: String, CaseIterable, Identifiable {
    case minimal, doodle, sticker, mochi, bitbot

    var id: Self { self }

    func silhouette(_ provider: Provider) -> Path {
        switch self {
        case .minimal: MinimalBuddy.shape(provider, radius: 50)
        case .doodle: DoodleBuddy.silhouette(provider)
        case .sticker: StickerBuddy.shape(provider, radius: 50)
        case .mochi: MochiBuddy.silhouette(provider)
        case .bitbot: BitbotBuddy.silhouette(provider)
        }
    }
}

/// The style picked by the user, or a different one each day.
struct BuddyChoice: RawRepresentable, Hashable {
    static let daily = Self(rawValue: "daily")

    let rawValue: String

    init(rawValue: String) { self.rawValue = rawValue }
    init(_ style: BuddyStyle) { rawValue = style.rawValue }

    func style(on date: Date) -> BuddyStyle {
        if self == .daily { return BuddyStyle.allCases[DailyPick.index(on: date, count: BuddyStyle.allCases.count)] }
        return BuddyStyle(rawValue: rawValue) ?? .minimal
    }
}

/// A provider's character: its body fills up with the quota left and its face shows how it's doing.
struct BuddyView: View {
    let style: BuddyStyle
    let provider: Provider
    let remainingPercent: Double?

    var body: some View {
        switch style {
        case .minimal: MinimalBuddy(provider: provider, remainingPercent: remainingPercent)
        case .doodle: DoodleBuddy(provider: provider, remainingPercent: remainingPercent)
        case .sticker: StickerBuddy(provider: provider, remainingPercent: remainingPercent)
        case .mochi: MochiBuddy(provider: provider, remainingPercent: remainingPercent)
        case .bitbot: BitbotBuddy(provider: provider, remainingPercent: remainingPercent)
        }
    }
}

extension Provider {
    var tint: Color {
        switch self {
        case .chatGPT: Color(red: 0.10, green: 0.70, blue: 0.55)
        case .claude: Color(red: 0.91, green: 0.49, blue: 0.34)
        }
    }
}
