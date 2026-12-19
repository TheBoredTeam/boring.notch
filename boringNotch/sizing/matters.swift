//
//  sizeMatters.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 05/08/24.
//

import Defaults
import Foundation
import SwiftUI

let downloadSneakSize: CGSize = .init(width: 65, height: 1)
let batterySneakSize: CGSize = .init(width: 160, height: 1)

let shadowPadding: CGFloat = 20
let defaultOpenNotchSize: CGSize = .init(width: 640, height: 190)
let openNotchWidthRange: ClosedRange<CGFloat> = 400...900
let openNotchHeightRange: ClosedRange<CGFloat> = 160...300
let cornerRadiusInsets: (opened: (top: CGFloat, bottom: CGFloat), closed: (top: CGFloat, bottom: CGFloat)) = (opened: (top: 19, bottom: 24), closed: (top: 6, bottom: 14))

enum MusicPlayerImageSizes {
    static let cornerRadiusInset: (opened: CGFloat, closed: CGFloat) = (opened: 13.0, closed: 4.0)
    static let size = (opened: CGSize(width: 90, height: 90), closed: CGSize(width: 20, height: 20))
}

@MainActor func getScreenFrame(_ screenUUID: String? = nil) -> CGRect? {
    var selectedScreen = NSScreen.main

    if let uuid = screenUUID {
        selectedScreen = NSScreen.screen(withUUID: uuid)
    }
    
    if let screen = selectedScreen {
        return screen.frame
    }
    
    return nil
}

@MainActor func getClosedNotchSize(screenUUID: String? = nil) -> CGSize {
    // Default notch size, to avoid using optionals
    var notchHeight: CGFloat = Defaults[.nonNotchHeight]
    var notchWidth: CGFloat = 185

    var selectedScreen = NSScreen.main

    if let uuid = screenUUID {
        selectedScreen = NSScreen.screen(withUUID: uuid)
    }

    // Check if the screen is available
    if let screen = selectedScreen {
        // Calculate and set the exact width of the notch
        if let topLeftNotchpadding: CGFloat = screen.auxiliaryTopLeftArea?.width,
           let topRightNotchpadding: CGFloat = screen.auxiliaryTopRightArea?.width
        {
            notchWidth = screen.frame.width - topLeftNotchpadding - topRightNotchpadding + 4
        }

        // Check if the Mac has a notch
        if screen.safeAreaInsets.top > 0 {
            // This is a display WITH a notch - use notch height settings
            notchHeight = Defaults[.notchHeight]
            if Defaults[.notchHeightMode] == .matchRealNotchSize {
                notchHeight = screen.safeAreaInsets.top
            } else if Defaults[.notchHeightMode] == .matchMenuBar {
                notchHeight = screen.frame.maxY - screen.visibleFrame.maxY
            }
        } else {
            // This is a display WITHOUT a notch - use non-notch height settings
            notchHeight = Defaults[.nonNotchHeight]
            if Defaults[.nonNotchHeightMode] == .matchMenuBar {
                notchHeight = screen.frame.maxY - screen.visibleFrame.maxY
            }
        }
    }

    return .init(width: notchWidth, height: notchHeight)
}

@MainActor func hasPhysicalNotch(screenUUID: String? = nil) -> Bool {
    let selectedScreen = screenUUID.flatMap { NSScreen.screen(withUUID: $0) } ?? NSScreen.main
    return (selectedScreen?.safeAreaInsets.top ?? 0) > 0
}

@MainActor func getMinimumOpenNotchWidth(screenUUID: String? = nil) -> CGFloat {
    let sideInset = Defaults[.cornerRadiusScaling]
        ? cornerRadiusInsets.opened.top
        : cornerRadiusInsets.opened.bottom
    let horizontalPadding = (sideInset + 12) * 2

    // Left side: Home + Shelf tabs (2 icons ~18pt + 15pt horizontal padding per side)
    let leftWidth: CGFloat = Defaults[.boringShelf] ? 96 : 0

    // Right side: visible original-size header controls (Mirror, Settings, Battery + optional "100%")
    var rightItems: [CGFloat] = []
    if Defaults[.showMirror] { rightItems.append(30) }
    if Defaults[.settingsIconInNotch] { rightItems.append(30) }
    if Defaults[.showBatteryIndicator] {
        // Default HStack spacing (8pt) + "100%" (~36pt) + 31pt battery symbol
        rightItems.append(Defaults[.showBatteryPercentage] ? 75 : 31)
    }
    let rightWidth = rightItems.reduce(0, +) + CGFloat(max(0, rightItems.count - 1)) * 4

    let innerRequiredWidth: CGFloat
    if hasPhysicalNotch(screenUUID: screenUUID) {
        let closedNotchWidth = getClosedNotchSize(screenUUID: screenUUID).width
        let sideWidth = max(leftWidth, rightWidth) + 4
        innerRequiredWidth = closedNotchWidth + (sideWidth * 2)
    } else {
        innerRequiredWidth = leftWidth + 16 + rightWidth
    }

    let requiredWidth = max(openNotchWidthRange.lowerBound, horizontalPadding + innerRequiredWidth)
    return ceil(requiredWidth / 10) * 10
}

@MainActor func getOpenNotchWidthRange(screenUUID: String? = nil) -> ClosedRange<CGFloat> {
    let minWidth = getMinimumOpenNotchWidth(screenUUID: screenUUID)
    let maxWidth = max(minWidth, openNotchWidthRange.upperBound)
    return minWidth...maxWidth
}

@MainActor func getOpenNotchSize(screenUUID: String? = nil) -> CGSize {
    let widthRange = getOpenNotchWidthRange(screenUUID: screenUUID)
    var width = min(max(Defaults[.openNotchWidth], widthRange.lowerBound), widthRange.upperBound)
    var height = min(
        max(Defaults[.openNotchHeight], openNotchHeightRange.lowerBound),
        openNotchHeightRange.upperBound
    )

    if let screenFrame = getScreenFrame(screenUUID) {
        width = min(width, screenFrame.width)
        height = min(height, max(0, screenFrame.height - shadowPadding))
    }

    return .init(width: width, height: height)
}

func getWindowSize(for openSize: CGSize) -> CGSize {
    .init(width: openSize.width, height: openSize.height + shadowPadding)
}
