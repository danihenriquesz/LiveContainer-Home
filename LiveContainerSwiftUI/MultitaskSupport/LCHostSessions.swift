// UIKit may disconnect and later reconnect a session with the same identifier.
// Only the launcher elects a main window. An app window can never claim it.
struct LCHostSessions {
    private(set) var main: String?
    private var native: [String: String] = [:]

    mutating func connectMain(_ id: String, connected: Set<String>) -> Bool {
        if let main, main != id, connected.contains(main) { return false }
        main = id
        return true
    }

    mutating func connectGuest(_ container: String, to id: String) {
        native = native.filter { $0.value != container }
        native[id] = container
    }

    mutating func discard(_ id: String) -> String? {
        if main == id { main = nil }
        return native.removeValue(forKey: id)
    }

    mutating func ended(_ container: String) {
        native = native.filter { $0.value != container }
    }
}
