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

// Unified logging (os_log) for Jitouch.
//
// The subsystem is the main bundle identifier (app.jitouch.Jitouch, or
// app.jitouch.Jitouch.debug for Debug builds), so messages can be read with
//   /usr/bin/log show --info --debug --predicate 'subsystem BEGINSWITH "app.jitouch"'
// or streamed with `log stream` and the same predicate.

#import <Foundation/Foundation.h>
#import <os/log.h>

static inline const char *JTLogSubsystem(void) {
    static const char *subsystem;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *identifier = NSBundle.mainBundle.bundleIdentifier ?: @"app.jitouch.Jitouch";
        subsystem = strdup(identifier.UTF8String);
    });
    return subsystem;
}

#define JT_LOG_CATEGORY(name, category)                              \
    static inline os_log_t name(void) {                              \
        static os_log_t log;                                         \
        static dispatch_once_t once;                                 \
        dispatch_once(&once, ^{                                      \
            log = os_log_create(JTLogSubsystem(), category);         \
        });                                                          \
        return log;                                                  \
    }

/// Gesture recognition and the commands it runs.
JT_LOG_CATEGORY(JTLogGesture, "gesture")
/// Multitouch devices: discovery, start and stop.
JT_LOG_CATEGORY(JTLogDevice, "device")
/// Per-frame touch data. Only logged in Debug builds, see JTLogTouchDebug.
JT_LOG_CATEGORY(JTLogTouch, "touch")
/// The CGEventTap and the mouse events it sees.
JT_LOG_CATEGORY(JTLogEventTap, "eventtap")
/// App launch, reload, wake, permissions, login item, legacy cleanup.
JT_LOG_CATEGORY(JTLogLifecycle, "lifecycle")
/// The preferences plist.
JT_LOG_CATEGORY(JTLogSettings, "settings")

#undef JT_LOG_CATEGORY

/// Touch logging runs for every trackpad frame, so it is compiled into Debug
/// builds only.
#ifdef DEBUG
#define JTLogTouchDebug(format, ...) os_log_debug(JTLogTouch(), format, ##__VA_ARGS__)
#else
#define JTLogTouchDebug(format, ...) do {} while (0)
#endif
