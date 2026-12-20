import SwiftUI

/// Everything Pro includes. The paywall lists these, so keep it in step with
/// what's actually locked in the app.
enum ProFeature: String, CaseIterable, Identifiable {
    case spending
    case insights
    case recaps
    case allyMap
    case appIcons
    case widgets
    case themes
    case shareStyles
    case streakFreezes
    case proBadge

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .spending: return "dollarsign.circle.fill"
        case .insights: return "chart.xyaxis.line"
        case .recaps: return "calendar.badge.clock"
        case .allyMap: return "map.fill"
        case .appIcons: return "app.badge.fill"
        case .widgets: return "square.grid.2x2.fill"
        case .themes: return "paintpalette.fill"
        case .shareStyles: return "sparkles"
        case .streakFreezes: return "snowflake"
        case .proBadge: return "crown.fill"
        }
    }

    var title: String {
        switch self {
        case .spending: return "Spending Tracker"
        case .insights: return "Deeper Stats"
        case .recaps: return "Monthly Recaps"
        case .allyMap: return "Ally Map"
        case .appIcons: return "App Icons"
        case .widgets: return "Home & Lock Screen Widgets"
        case .themes: return "Premium Themes"
        case .shareStyles: return "Share Card Styles & Stickers"
        case .streakFreezes: return "Streak Freezes"
        case .proBadge: return "Pro Badge"
        }
    }

    var subtitle: String {
        switch self {
        case .spending: return "See what your habit costs: by week, month, year and drink."
        case .insights: return "Year heat map, your peak hours and days, monthly trends and caffeine."
        case .recaps: return "A shareable recap card for every month, plus new card styles for Wrapped."
        case .allyMap: return "Filter the guide map to just allies or imposters, browse any city before a trip, and see every place you've reported."
        case .appIcons: return "Silver, Midnight, Neon, Forest and Sunset for your home screen."
        case .widgets: return "Quick add, streak and chart widgets on your home and lock screen."
        case .themes: return "Midnight, Neon, Forest and Sunset. Make the app yours."
        case .shareStyles: return "More looks, formats and stickers for the drinks you share."
        case .streakFreezes: return "3 a month. They kick in on their own when you miss a day."
        case .proBadge: return "A crown next to your name on leaderboards and the feed."
        }
    }

    var gradient: [Color] {
        switch self {
        case .spending: return [.green, .mint]
        case .insights: return [.indigo, .blue]
        case .recaps: return [.dietCokeRed, .orange]
        case .allyMap: return [.green, .teal]
        case .appIcons: return [.gray, .black]
        case .widgets: return [.blue, .cyan]
        case .themes: return [.purple, .pink]
        case .shareStyles: return [.pink, .orange]
        case .streakFreezes: return [.cyan, .blue]
        case .proBadge: return [.orange, .yellow]
        }
    }
}
