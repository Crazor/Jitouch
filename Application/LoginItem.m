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

#import "LoginItem.h"
#import <ServiceManagement/ServiceManagement.h>

static NSString * const kLaunchAtLoginOffered = @"LaunchAtLoginOffered";

@implementation LoginItem

+ (BOOL)enabled {
    return SMAppService.mainAppService.status == SMAppServiceStatusEnabled;
}

+ (void)setEnabled:(BOOL)enabled {
    SMAppService *service = SMAppService.mainAppService;
    NSError *error = nil;
    BOOL ok = enabled ? [service registerAndReturnError:&error]
                      : [service unregisterAndReturnError:&error];
    if (!ok)
        os_log_error(JTLogLifecycle(), "Could not %{public}s launch at login: %{public}@", enabled ? "enable" : "disable", error);
    if (enabled && service.status == SMAppServiceStatusRequiresApproval)
        [SMAppService openSystemSettingsLoginItems];
}

+ (void)enableOnFirstLaunch {
#ifndef DEBUG
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults boolForKey:kLaunchAtLoginOffered])
        return;
    [defaults setBool:YES forKey:kLaunchAtLoginOffered];
    // A main app that was never registered reports NotFound, not NotRegistered.
    SMAppServiceStatus status = SMAppService.mainAppService.status;
    if (status == SMAppServiceStatusNotRegistered || status == SMAppServiceStatusNotFound) {
        os_log_info(JTLogLifecycle(), "First launch: enabling launch at login.");
        [self setEnabled:YES];
    }
#endif
}

@end
