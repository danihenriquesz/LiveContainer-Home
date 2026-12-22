//
//  MultitaskManager.swift
//  LiveContainer
//
//  Created by s s on 2026/3/20.
//

import Foundation

enum MultitaskMode : Int {
    case virtualWindow = 0
    case nativeWindow = 1
}

@objc class MultitaskManager : NSObject {
    private static let lock = NSLock()
    private static var counts: [String: Int] = [:]
    
    @objc class func registerMultitaskContainer(container: String) {
        lock.lock()
        defer { lock.unlock() }
        counts[container, default: 0] += 1
    }
    
    @objc class func unregisterMultitaskContainer(container: String) {
        lock.lock()
        defer { lock.unlock() }
        guard let count = counts[container] else { return }
        counts[container] = count > 1 ? count - 1 : nil
    }
    
    @objc class func isUsing(container: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return counts[container] != nil
    }
    
    @objc class func isMultitasking() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return !counts.isEmpty
    }
}
