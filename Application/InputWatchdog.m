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

#import "InputWatchdog.h"
#import "Gesture.h"
#import <stdatomic.h>
#import <time.h>

NSNotificationName const InputWatchdogAccessibilityDidChangeNotification = @"InputWatchdogAccessibilityDidChange";

static const uint64_t kSecond = NSEC_PER_SEC;
// How long one path may stay quiet while the other is busy.
static const uint64_t kQuietLimit = 2 * kSecond;
// At most one recovery of each kind in this time.
static const uint64_t kCooldown = 30 * kSecond;
// Activity needed on the busy path before the quiet one counts as dead:
// about a second of cursor movement at 90-120 frames per second, and a
// short scroll gesture.
static const int kMovingFramesNeeded = 100;
static const int kPhasedScrollsNeeded = 15;

// Uptime does not advance while the Mac sleeps, so a sleep is never
// mistaken for a quiet path.
static uint64_t Now(void) {
    return clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
}

static _Atomic uint64_t lastTapEvent;
static _Atomic uint64_t lastTouchFrame;
// Trackpad frames with one finger moving since the last tap event.
static _Atomic int movingFramesSinceTapEvent;
// Phased scroll events at the tap since the last touch frame.
static _Atomic int phasedScrollsSinceTouchFrame;

void InputWatchdogNoteTapEvent(CGEventType type, CGEventRef event) {
    atomic_store(&lastTapEvent, Now());
    atomic_store(&movingFramesSinceTapEvent, 0);
    // Trackpads and the Magic Mouse send continuous scrolls with a phase;
    // a wheel mouse sends neither. Momentum scrolls follow a lifted finger.
    if (type == kCGEventScrollWheel &&
        CGEventGetIntegerValueField(event, kCGScrollWheelEventIsContinuous) &&
        CGEventGetIntegerValueField(event, kCGScrollWheelEventScrollPhase) != 0)
        atomic_fetch_add(&phasedScrollsSinceTouchFrame, 1);
}

void InputWatchdogNoteFrame(BOOL trackpad, int touching, float x, float y) {
    static float lastX = -1, lastY = -1;
    if (touching > 0) {
        atomic_store(&lastTouchFrame, Now());
        atomic_store(&phasedScrollsSinceTouchFrame, 0);
    }
    if (trackpad && touching == 1) {
        if (lastX >= 0 && fabsf(x - lastX) + fabsf(y - lastY) > 0.001f)
            atomic_fetch_add(&movingFramesSinceTapEvent, 1);
        lastX = x;
        lastY = y;
    } else {
        lastX = lastY = -1;
    }
}

static Gesture *gesture;
static NSTimer *timer;
static InputWatchdogAccess currentAccess;
static BOOL tapWasHealthy = YES;
static uint64_t lastTapRecovery, lastDeviceRecovery;

@implementation InputWatchdog

+ (BOOL)accessibilityTrusted {
    return currentAccess == InputWatchdogAccessFull;
}

+ (InputWatchdogAccess)accessibilityAccess {
    return currentAccess;
}

+ (InputWatchdogAccess)currentAccessibilityAccess {
    if (@available(macOS 27.3, *)) {
        // AXIsProcessTrusted is also YES when only some apps may be controlled.
        NSDictionary *allApps = @{(__bridge id)kAXTrustedCheckOptionTargetBundleIdentifier:
                                      (__bridge id)kAXTrustedCheckTargetAllApplications};
        if (AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)allApps))
            return InputWatchdogAccessFull;
        return AXIsProcessTrusted() ? InputWatchdogAccessPartial : InputWatchdogAccessNone;
    }
    return AXIsProcessTrusted() ? InputWatchdogAccessFull : InputWatchdogAccessNone;
}

+ (void)startWithGesture:(Gesture *)aGesture {
    gesture = aGesture;
    currentAccess = [self currentAccessibilityAccess];
    atomic_store(&lastTapEvent, Now());
    atomic_store(&lastTouchFrame, Now());
    [timer invalidate];
    timer = [NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
    timer.tolerance = 0.2;
}

// Movement seen before the tap existed or while it was disabled says nothing
// about the new tap, so the cross-check starts over.
static void ResetTapCrossCheck(void) {
    atomic_store(&movingFramesSinceTapEvent, 0);
    atomic_store(&lastTapEvent, Now());
}

+ (void)tick:(NSTimer *)aTimer {
    [self checkAccessibility];
    [self checkEventTap];
    [self crossCheck];
}

+ (void)checkAccessibility {
    InputWatchdogAccess nowAccess = [self currentAccessibilityAccess];
    if (nowAccess == currentAccess)
        return;
    BOOL wasTrusted = self.accessibilityTrusted;
    currentAccess = nowAccess;
    static const char *names[] = {"none", "only some apps", "all apps"};
    os_log(LogLifecycle(), "Accessibility permission changed: %{public}s.", names[currentAccess]);
    if (self.accessibilityTrusted && !wasTrusted) {
        // A tap made without the permission never sees events.
        [gesture recreateEventTap];
        ResetTapCrossCheck();
    }
    [NSNotificationCenter.defaultCenter postNotificationName:InputWatchdogAccessibilityDidChangeNotification object:nil];
}

// Disabled or missing taps. Without the permission there is nothing to fix.
+ (void)checkEventTap {
    if (!self.accessibilityTrusted || [gesture eventTapIsEnabled]) {
        tapWasHealthy = YES;
        return;
    }
    BOOL fixed = [gesture enableEventTap] || [gesture recreateEventTap];
    if (fixed) {
        ResetTapCrossCheck();
        os_log(LogEventTap(), "Event tap was disabled or missing; restored it.");
    } else if (tapWasHealthy)
        os_log_error(LogEventTap(), "Event tap is disabled or missing and cannot be restored; retrying every second.");
    tapWasHealthy = fixed;
}

+ (void)crossCheck {
    uint64_t now = Now();

    if (self.accessibilityTrusted &&
        atomic_load(&movingFramesSinceTapEvent) >= kMovingFramesNeeded &&
        now - atomic_load(&lastTapEvent) > kQuietLimit &&
        now - lastTapRecovery > kCooldown) {
        lastTapRecovery = now;
        atomic_store(&movingFramesSinceTapEvent, 0);
        os_log_error(LogEventTap(), "A finger moved on the trackpad, but the event tap saw nothing; recreating it.");
        [gesture recreateEventTap];
    }

    if (atomic_load(&phasedScrollsSinceTouchFrame) >= kPhasedScrollsNeeded &&
        now - atomic_load(&lastTouchFrame) > kQuietLimit &&
        now - lastDeviceRecovery > kCooldown) {
        lastDeviceRecovery = now;
        atomic_store(&phasedScrollsSinceTouchFrame, 0);
        os_log_error(LogDevice(), "Trackpad or Magic Mouse scrolls arrived, but no touch frames; reloading the multitouch devices.");
        [gesture reload];
    }
}

@end
