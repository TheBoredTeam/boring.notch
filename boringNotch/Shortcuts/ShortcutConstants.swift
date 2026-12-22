//
//  ShortcutConstants.swift
//  boringNotch
//
//  Created by Richard Kunkli on 16/08/2024.
//

import KeyboardShortcuts
import SwiftUI

extension KeyboardShortcuts.Name {
    static let toggleSneakPeek = Self("toggleSneakPeek", initial: .init(.h, modifiers: [.command, .shift]))
    static let switchWindows = Self("switchWindows", initial: .init(.tab, modifiers: [.option]))
    static let switchWindowsBackwards = Self("switchWindowsBackwards", initial: .init(.tab, modifiers: [.option, .shift]))
    static let cancelWindowSwitch = Self("cancelWindowSwitch", initial: .init(.escape, modifiers: [.option]))
    static let toggleNotchOpen = Self("toggleNotchOpen", initial: .init(.i, modifiers: [.command, .shift]))
}
