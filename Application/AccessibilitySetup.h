/*
 * This file is part of Jitouch.
 *
 * Copyright 2026 Daniel Herrmann
 *
 * Jitouch is free software: you can redistribute it and/or modify it under
 * the terms of the GNU General Public License as published by the Free Software
 * Foundation, either version 3 of the License, or (at your option) any later
 * version.
 *
 * Jitouch is distributed in the hope that it will be useful, but WITHOUT
 * ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
 * FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License along with
 * Jitouch. If not, see <https://www.gnu.org/licenses/>.
 */

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// The window that walks the user through granting Jitouch the permission
/// macOS calls Accessibility (System & App Protection Override on macOS 27.3,
/// Device Control and Data Access on 27.0-27.2).
///
/// macOS shows its own prompt only once per app and keeps that record even
/// across `tccutil reset`, so Jitouch cannot rely on it. The window explains
/// the steps for the running macOS version, opens System Settings, and closes
/// itself once InputWatchdog sees access to all apps.
@interface AccessibilitySetup : NSObject

/// Shows the window, or brings it to the front.
+ (void)show;

@end

/// Back to a menu-bar-only app when `closing` closes, unless another titled
/// window (preferences or setup) is still open.
void JTHideDockIconUnlessWindowsRemain(NSWindow *closing);

NS_ASSUME_NONNULL_END
