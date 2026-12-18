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
    case proMax18Alt = "iPhone19,3"
    case pro18 = "iPhone19,2"
    case duo = "iPhone19,4"
    case proMax17 = "iPhone18,2"
    case pro17 = "iPhone18,1"
    case base17 = "iPhone18,3"
    case air = "iPhone18,4"
    case e17 = "iPhone18,5"
    case proMax16 = "iPhone17,2"
    case pro16 = "iPhone17,1"
    case plus16 = "iPhone17,4"
    case base16 = "iPhone17,3"
    case e16 = "iPhone17,5"
    case proMax15 = "iPhone16,2"
    case pro15 = "iPhone16,1"
    case plus15 = "iPhone15,5"
    case base15 = "iPhone15,4"
    case proMax14 = "iPhone15,3"
    case pro14 = "iPhone15,2"
    case plus14 = "iPhone14,8"
    case base14 = "iPhone14,7"
    case proMax13 = "iPhone14,3"
    case pro13 = "iPhone14,2"
    case base13 = "iPhone14,5"
    case mini13 = "iPhone14,4"
    case se3 = "iPhone14,6"

    var name: String? {
        switch self {
        case .real: return nil
        case .proMax18: return "iPhone 18 Pro Max"
        case .proMax18Alt: return "iPhone 18 Pro Max"
        case .pro18: return "iPhone 18 Pro"
        case .duo: return "iPhone Duo"
        case .proMax17: return "iPhone 17 Pro Max"
        case .pro17: return "iPhone 17 Pro"
        case .base17: return "iPhone 17"
        case .air: return "iPhone Air"
        case .e17: return "iPhone 17e"
        case .proMax16: return "iPhone 16 Pro Max"
        case .pro16: return "iPhone 16 Pro"
        case .plus16: return "iPhone 16 Plus"
        case .base16: return "iPhone 16"
        case .e16: return "iPhone 16e"
        case .proMax15: return "iPhone 15 Pro Max"
        case .pro15: return "iPhone 15 Pro"
        case .plus15: return "iPhone 15 Plus"
        case .base15: return "iPhone 15"
        case .proMax14: return "iPhone 14 Pro Max"
        case .pro14: return "iPhone 14 Pro"
        case .plus14: return "iPhone 14 Plus"
        case .base14: return "iPhone 14"
        case .proMax13: return "iPhone 13 Pro Max"
        case .pro13: return "iPhone 13 Pro"
        case .base13: return "iPhone 13"
        case .mini13: return "iPhone 13 mini"
        case .se3: return "iPhone SE (2022)"
        }
    }

    // Retain the original choice for upgrades. Both variants have the same marketing name.
    var menuName: String? {
        guard let name else { return nil }
        switch self {
        case .proMax18, .proMax18Alt: return name + " (" + rawValue + ")"
        default: return name
        }
    }

    static let groups: [(title: String, options: [Self])] = [
        ("iPhone 18", [.proMax18, .proMax18Alt, .pro18, .duo]),
        ("iPhone 17", [.proMax17, .pro17, .base17, .air, .e17]),
        ("iPhone 16", [.proMax16, .pro16, .plus16, .base16, .e16]),
        ("iPhone 15", [.proMax15, .pro15, .plus15, .base15]),
        ("iPhone 14", [.proMax14, .pro14, .plus14, .base14]),
        ("iPhone 13 / SE", [.proMax13, .pro13, .base13, .mini13, .se3])
    ]

    init(saved: String?) {
        self = Self(rawValue: saved ?? "") ?? .real
    }
}

// Each installed copy has its own file. Re-read it before editing only this key,
// then verify the on-disk value before changing the picker's selection.
struct LCDeviceProfileStore {
    static let key = "LCDeviceModelIdentifier"
    enum Issue: Error { case unreadable, invalidProfile, conflict, failedVerification }
    let file: URL

    private func readSettings() throws -> [String: Any] {
        let data = try Data(contentsOf: file)
        guard let dict = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
            as? [String: Any] else { throw Issue.unreadable }
        return dict
    }

    private func resolve(_ settings: [String: Any]) throws -> LCDeviceProfile {
        guard let value = settings[Self.key] else { return .real }
        guard let code = value as? String, let profile = LCDeviceProfile(rawValue: code)
            else { throw Issue.invalidProfile }
        return profile
    }

    func read() throws -> LCDeviceProfile {
        try resolve(readSettings())
    }

    func save(_ choice: LCDeviceProfile, replacing previous: LCDeviceProfile) throws {
        var settings = try readSettings()
        // Don't silently override a newer setting made by another instance.
        do {
            let current = try resolve(settings)
            guard current == previous || current == choice else { throw Issue.conflict }
        } catch Issue.invalidProfile {
            // An unrecognized value can be repaired through an explicit reset.
            guard choice == .real else { throw Issue.invalidProfile }
        }
        if choice == .real {
            settings.removeValue(forKey: Self.key)
        } else {
            settings[Self.key] = choice.rawValue
        }
        let bytes = try PropertyListSerialization.data(fromPropertyList: settings, format: .binary, options: 0)
        try bytes.write(to: file, options: .atomic)
        let verified = try readSettings()
        guard try resolve(verified) == choice, choice != .real || verified[Self.key] == nil
            else { throw Issue.failedVerification }
    }
}
