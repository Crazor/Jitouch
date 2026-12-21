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

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Launch at login through SMAppService.mainApp, and removal of the
/// LaunchAgents that earlier Jitouch versions installed.
@interface LoginItem : NSObject

@property (class, nonatomic, readonly) BOOL enabled;

/// Registers or unregisters the app as a login item. If macOS wants the
/// user's approval, opens System Settings → Login Items.
+ (void)setEnabled:(BOOL)enabled;

/// Turns launch at login on the first time Jitouch runs, so it behaves like
/// the LaunchAgent it replaces. Later choices of the user are left alone.
/// Does nothing in Debug builds.
+ (void)enableOnFirstLaunch;

/// Unloads and deletes the LaunchAgents of earlier versions. The job this
/// process itself runs in (if any) stays loaded until Quit, see below.
+ (void)removeLegacyLaunchAgents;

/// If a legacy LaunchAgent started this process, unloads that job, so its
/// KeepAlive does not relaunch Jitouch. launchd terminates this process.
+ (void)unloadOwnLegacyJob;

@end

NS_ASSUME_NONNULL_END
