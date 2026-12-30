import SwiftUI

/// Light-mode zinc tokens matching shadcn/ui's default neutral scale.
enum KitTokens {
    static let background = Color.white
    static let foreground = Color(red: 0.035, green: 0.035, blue: 0.043)
    static let card = Color.white
    static let cardForeground = foreground
    static let popover = Color.white
    static let popoverForeground = foreground
    static let primary = Color(red: 0.094, green: 0.094, blue: 0.106)
    static let primaryForeground = Color(red: 0.980, green: 0.980, blue: 0.980)
    static let secondary = Color(red: 0.957, green: 0.957, blue: 0.961)
    static let secondaryForeground = primary
    static let muted = Color(red: 0.957, green: 0.957, blue: 0.961)
    static let mutedForeground = Color(red: 0.443, green: 0.443, blue: 0.478)
    static let accent = Color(red: 0.957, green: 0.957, blue: 0.961)
    static let accentForeground = primary
    static let destructive = Color(red: 0.937, green: 0.267, blue: 0.267)
    static let destructiveForeground = Color(red: 0.980, green: 0.980, blue: 0.980)
    static let border = Color(red: 0.894, green: 0.894, blue: 0.906)
    static let input = Color(red: 0.894, green: 0.894, blue: 0.906)
    static let ring = Color(red: 0.094, green: 0.094, blue: 0.106)

    static let zinc50 = Color(red: 0.980, green: 0.980, blue: 0.980)
    static let zinc100 = secondary
    static let zinc200 = border
    static let zinc500 = mutedForeground
    static let zinc900 = primary
    static let zinc950 = foreground

    /// 0.5rem.
    static let radius: CGFloat = 8
    static let radiusSm: CGFloat = 4
    static let radiusMd: CGFloat = 6
    static let radiusLg: CGFloat = 8
    static let radiusXl: CGFloat = 12

    static let hairline: CGFloat = 1
}

enum KitButtonVariant {
    case `default`
    case secondary
    case outline
    case ghost
    case destructive
}

enum KitButtonSize {
    case `default`
    case sm
    case lg
    case icon

    var height: CGFloat {
        switch self {
        case .default, .icon: return 36
        case .sm: return 32
        case .lg: return 40
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .default: return 16
        case .sm: return 12
        case .lg: return 32
        case .icon: return 0
        }
    }

    var fontSize: CGFloat {
        switch self {
        case .sm: return 12
        case .default, .lg: return 14
        case .icon: return 15
        }
    }
}
