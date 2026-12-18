// LiveContainer Home • 2026-12-18
import Foundation

enum LCLaunchPolicy {
    static func multitask(preference: Bool?, global: Bool, classicMode: UInt) -> Bool {
        classicMode == 0 && (preference ?? global)
    }
}

// The empty value removes the setting from LCAppInfo.plist. Only the guest's
// hardware model is simulated. No profile carries personal identifiers.
enum LCDeviceProfile: String, CaseIterable {
    case real = ""
    case proMax18 = "iPhone19,7"
    case pro18 = "iPhone19,2"
    case proMax17 = "iPhone18,2"
    case pro17 = "iPhone18,1"
    case base17 = "iPhone18,3"
    case air = "iPhone18,4"
    case proMax16 = "iPhone17,2"
    case proMax15 = "iPhone16,2"

    var name: String? {
        switch self {
        case .real: return nil
        case .proMax18: return "iPhone 18 Pro Max"
        case .pro18: return "iPhone 18 Pro"
        case .proMax17: return "iPhone 17 Pro Max"
        case .pro17: return "iPhone 17 Pro"
        case .base17: return "iPhone 17"
        case .air: return "iPhone Air"
        case .proMax16: return "iPhone 16 Pro Max"
        case .proMax15: return "iPhone 15 Pro Max"
        }
    }

    init(saved: String?) {
        self = Self(rawValue: saved ?? "") ?? .real
    }
}
