//
//  CGSSpace.swift
//  boringNotch
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.
//
// Original source: https://github.com/avaidyam/Parrot/
// Modified by Alexander on 2024-10-27

import AppKit

/// Small Spaces API wrapper.
public final class CGSSpace {
    private let functions: CGSSpaceFunctions?
    private let identifier: CGSSpaceID

    public var windows: Set<NSWindow> = [] {
        didSet {
            guard let functions else { return }
            let remove = oldValue.subtracting(self.windows)
            let add = self.windows.subtracting(oldValue)

            functions.removeWindows(functions.connection(),
                                    remove.map { $0.windowNumber } as NSArray,
                                    [self.identifier])
            functions.addWindows(functions.connection(),
                                 add.map { $0.windowNumber } as NSArray,
                                 [self.identifier])
        }
    }

    /// Initialized `CGSSpace`s *MUST* be de-initialized upon app exit!
    public convenience init(level: Int = 0) {
        self.init(level: level, functions: .system)
    }

    init(level: Int, functions: CGSSpaceFunctions?) {
        self.functions = functions
        guard let functions else {
            NSLog("CGSSpace: private functions are missing, the notch uses its normal window level")
            self.identifier = 0
            return
        }
        let flag = 0x1 // this value MUST be 1, otherwise, Finder decides to draw desktop icons
        self.identifier = functions.create(functions.connection(), flag, nil)
        functions.setAbsoluteLevel(functions.connection(), self.identifier, level)
        functions.show(functions.connection(), [self.identifier])
    }

    deinit {
        guard let functions else { return }
        functions.hide(functions.connection(), [self.identifier])
        functions.destroy(functions.connection(), self.identifier)
    }
}

typealias CGSConnectionID = UInt
typealias CGSSpaceID = UInt64

struct CGSSpaceFunctions {
    typealias Connection = @convention(c) () -> CGSConnectionID
    typealias Create = @convention(c) (CGSConnectionID, Int, NSDictionary?) -> CGSSpaceID
    typealias Destroy = @convention(c) (CGSConnectionID, CGSSpaceID) -> Void
    typealias SetAbsoluteLevel = @convention(c) (CGSConnectionID, CGSSpaceID, Int) -> Void
    typealias ChangeWindows = @convention(c) (CGSConnectionID, NSArray, NSArray) -> Void
    typealias ChangeSpaces = @convention(c) (CGSConnectionID, NSArray) -> Void

    static let system: CGSSpaceFunctions? = {
        let path = "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics"
        guard let library = dlopen(path, RTLD_LAZY) else { return nil }
        return CGSSpaceFunctions { dlsym(library, $0) }
    }()

    let connection: Connection
    let create: Create
    let destroy: Destroy
    let setAbsoluteLevel: SetAbsoluteLevel
    let addWindows: ChangeWindows
    let removeWindows: ChangeWindows
    let hide: ChangeSpaces
    let show: ChangeSpaces

    init?(lookup: (String) -> UnsafeMutableRawPointer?) {
        guard let connection = lookup("_CGSDefaultConnection"),
              let create = lookup("CGSSpaceCreate"),
              let destroy = lookup("CGSSpaceDestroy"),
              let setAbsoluteLevel = lookup("CGSSpaceSetAbsoluteLevel"),
              let addWindows = lookup("CGSAddWindowsToSpaces"),
              let removeWindows = lookup("CGSRemoveWindowsFromSpaces"),
              let hide = lookup("CGSHideSpaces"),
              let show = lookup("CGSShowSpaces")
        else { return nil }
        self.connection = unsafeBitCast(connection, to: Connection.self)
        self.create = unsafeBitCast(create, to: Create.self)
        self.destroy = unsafeBitCast(destroy, to: Destroy.self)
        self.setAbsoluteLevel = unsafeBitCast(setAbsoluteLevel, to: SetAbsoluteLevel.self)
        self.addWindows = unsafeBitCast(addWindows, to: ChangeWindows.self)
        self.removeWindows = unsafeBitCast(removeWindows, to: ChangeWindows.self)
        self.hide = unsafeBitCast(hide, to: ChangeSpaces.self)
        self.show = unsafeBitCast(show, to: ChangeSpaces.self)
    }
}
