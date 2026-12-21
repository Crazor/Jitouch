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

/// Removes what earlier Jitouch versions left behind to start themselves:
///
/// | Version                         | Mechanism                                | Agent file                  | Label                            |
/// |---------------------------------|------------------------------------------|-----------------------------|----------------------------------|
/// | 2.x up to 2.79                  | login item → Jitouch.prefPane/…/Jitouch.app | –                        | –                                |
/// | 2.80 – 2.82.1 (JitouchApp)      | LaunchAgent, KeepAlive                   | com.jitouch.Jitouch.plist   | com.jitouch.Jitouch.agent        |
/// | Jitouch-project 2021 – 2023     | LaunchAgent, KeepAlive while prefPane exists | com.jitouch.Jitouch.plist | io.github.jitouchproject.Jitouch |
/// | 3.x, one commit (c4b74ca)       | LaunchAgent                              | app.jitouch.Jitouch.plist   | io.github.jitouchproject.Jitouch |
/// | 3.x up to SMAppService          | LaunchAgent, KeepAlive                   | app.jitouch.Jitouch.plist   | app.jitouch.Jitouch              |
///
/// The 2.x apps (bundle ID com.jitouch.Jitouch) live inside Jitouch.prefPane.
@interface LegacyCleanup : NSObject

/// Unloads and deletes legacy LaunchAgents, removes legacy login items, quits
/// running 2.x copies, and offers to move an old Jitouch.prefPane to the Trash.
/// The LaunchAgent job this process itself runs in (if any) stays loaded
/// until Quit, see below.
+ (void)run;

/// If a legacy LaunchAgent started this process, unloads that job, so its
/// KeepAlive does not relaunch Jitouch. launchd terminates this process.
+ (void)unloadOwnLegacyJob;

@end

NS_ASSUME_NONNULL_END
