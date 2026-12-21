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

// Labels of the LaunchAgents written by Jitouch 2.x (com.) and early 3.x (app.).
static NSArray<NSString *> *LegacyLabels(void) {
    return @[@"com.jitouch.Jitouch", @"app.jitouch.Jitouch"];
}

// launchd sets XPC_SERVICE_NAME to the label of the job it started.
static NSString * _Nullable OwnJobLabel(void) {
    const char *name = getenv("XPC_SERVICE_NAME");
    return name ? @(name) : nil;
}

static void Bootout(NSString *label, BOOL wait) {
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/bin/launchctl"];
    task.arguments = @[@"bootout", [NSString stringWithFormat:@"gui/%u/%@", getuid(), label]];
    // Fails harmlessly when the job is not loaded; keep that out of the log.
    task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
    task.standardError = [NSFileHandle fileHandleWithNullDevice];
    NSError *error = nil;
    if (![task launchAndReturnError:&error]) {
        DDLogWarn(@"Could not run launchctl bootout %@: %@", label, error);
        return;
    }
    if (wait)
        [task waitUntilExit];
}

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
        DDLogWarn(@"Could not %@ launch at login: %@", enabled ? @"enable" : @"disable", error);
    if (enabled && service.status == SMAppServiceStatusRequiresApproval)
        [SMAppService openSystemSettingsLoginItems];
}

+ (void)enableOnFirstLaunch {
#ifndef DEBUG
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults boolForKey:kLaunchAtLoginOffered])
        return;
    [defaults setBool:YES forKey:kLaunchAtLoginOffered];
    if (SMAppService.mainAppService.status == SMAppServiceStatusNotRegistered) {
        DDLogInfo(@"First launch: enabling launch at login.");
        [self setEnabled:YES];
    }
#endif
}

+ (void)removeLegacyLaunchAgents {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *ownLabel = OwnJobLabel();
    for (NSString *label in LegacyLabels()) {
        NSString *path = [[NSString stringWithFormat:@"~/Library/LaunchAgents/%@.plist", label]
                          stringByStandardizingPath];
        if ([fm fileExistsAtPath:path]) {
            NSError *error = nil;
            if ([fm removeItemAtPath:path error:&error])
                DDLogInfo(@"Removed legacy LaunchAgent %@", path);
            else
                DDLogWarn(@"Could not remove legacy LaunchAgent %@: %@", path, error);
        }
        // Booting out our own job would terminate us; that happens at Quit.
        if (![label isEqualToString:ownLabel])
            Bootout(label, YES);
    }
}

+ (void)unloadOwnLegacyJob {
    NSString *ownLabel = OwnJobLabel();
    if (ownLabel && [LegacyLabels() containsObject:ownLabel]) {
        DDLogInfo(@"Unloading legacy LaunchAgent job %@", ownLabel);
        Bootout(ownLabel, YES);
    }
}

@end
