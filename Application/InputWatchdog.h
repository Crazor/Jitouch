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

@class Gesture;

NS_ASSUME_NONNULL_BEGIN

/// Posted on the main thread when the Accessibility permission changes
/// (see InputWatchdogAccess) while Jitouch runs.
extern NSNotificationName const InputWatchdogAccessibilityDidChangeNotification;

typedef NS_ENUM(NSInteger, InputWatchdogAccess) {
    InputWatchdogAccessNone,
    /// macOS 27.3 and later: allowed to control only some apps ("Choose
    /// Apps"). The event tap needs every app, so this is not enough.
    InputWatchdogAccessPartial,
    InputWatchdogAccessFull,
};

/// Keeps Jitouch's two input paths alive without restarting the process:
/// the Quartz event tap (clicks, scrolls, mouse moves) and the
/// MultitouchSupport frame callbacks (touches).
///
/// Every second it
/// - re-enables or recreates an event tap that is disabled or missing,
/// - follows the Accessibility permission, and recreates the tap as soon as
///   the permission comes back,
/// - checks each path against the other: one finger moving the cursor on a
///   trackpad must produce events at the tap, and a phased (trackpad or
///   Magic Mouse) scroll at the tap must come with touch frames. When one
///   side goes quiet while the other is busy, it recreates the tap or
///   reloads the multitouch devices.
///
/// Idle time trips nothing: both checks need activity on the other path.
@interface InputWatchdog : NSObject

/// YES only for InputWatchdogAccessFull.
@property (class, nonatomic, readonly) BOOL accessibilityTrusted;
@property (class, nonatomic, readonly) InputWatchdogAccess accessibilityAccess;
/// Jitouch is in the list in System Settings, but macOS does not allow it:
/// it is switched off, or its entry belongs to an earlier signature (after
/// an update from an ad-hoc-signed build, or a rebuild).
@property (class, nonatomic, readonly) BOOL accessibilityEntryDenied;

/// Asks macOS directly; the properties above are as of the last check.
+ (InputWatchdogAccess)currentAccessibilityAccess;

+ (void)startWithGesture:(Gesture *)gesture;

/// Checks the permission at once instead of at the next tick.
+ (void)checkAccessibilityNow;

@end

/// TCCAccessPreflight for Accessibility: 0 allowed, 1 listed but not
/// allowed, 2 not listed, -1 unknown. Cached per process by TCC.
int InputWatchdogAccessibilityPreflight(void);

// Called from the event tap callback (main thread).
void InputWatchdogNoteTapEvent(CGEventType type, CGEventRef event);

// Called from the multitouch frame callbacks (MultitouchSupport's thread).
// touching: fingers in the touching state; x, y: position of the first one.
void InputWatchdogNoteFrame(BOOL trackpad, int touching, float x, float y);

NS_ASSUME_NONNULL_END
