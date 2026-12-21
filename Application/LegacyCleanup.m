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

#import "LegacyCleanup.h"
#import <CoreServices/CoreServices.h>

static NSString * const kLegacyBundleID = @"com.jitouch.Jitouch";
static NSString * const kDeclinedPrefPanes = @"LegacyPrefPanesKept";

// Every label a Jitouch LaunchAgent has had; see the table in the header.
static NSArray<NSString *> *LegacyLabels(void) {
    return @[@"com.jitouch.Jitouch.agent",
             @"io.github.jitouchproject.Jitouch",
             @"app.jitouch.Jitouch",
             @"com.jitouch.Jitouch"];
}

static NSArray<NSString *> *LegacyAgentPaths(void) {
    NSMutableArray *paths = [NSMutableArray array];
    for (NSString *name in @[@"com.jitouch.Jitouch", @"app.jitouch.Jitouch", @"io.github.jitouchproject.Jitouch"])
        [paths addObject:[[NSString stringWithFormat:@"~/Library/LaunchAgents/%@.plist", name]
                          stringByStandardizingPath]];
    return paths;
}

static NSArray<NSString *> *LegacyPrefPanePaths(void) {
    return @[[@"~/Library/PreferencePanes/Jitouch.prefPane" stringByStandardizingPath],
             @"/Library/PreferencePanes/Jitouch.prefPane"];
}

// launchd sets XPC_SERVICE_NAME to the label of the job it started.
static NSString * _Nullable OwnJobLabel(void) {
    const char *name = getenv("XPC_SERVICE_NAME");
    return name ? @(name) : nil;
}

static void Bootout(NSString *label) {
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/bin/launchctl"];
    task.arguments = @[@"bootout", [NSString stringWithFormat:@"gui/%u/%@", getuid(), label]];
    // Fails harmlessly when the job is not loaded; keep that out of the log.
    task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
    task.standardError = [NSFileHandle fileHandleWithNullDevice];
    NSError *error = nil;
    if (![task launchAndReturnError:&error]) {
        os_log_error(JTLogLifecycle(), "Could not run launchctl bootout %{public}@: %{public}@", label, error);
        return;
    }
    [task waitUntilExit];
    if (task.terminationStatus == 0)
        os_log_info(JTLogLifecycle(), "Unloaded legacy LaunchAgent job %{public}@", label);
}

@implementation LegacyCleanup

+ (void)run {
    [self removeLaunchAgents];
    [self removeLoginItems];
    [self quitLegacyApps];
    [self offerToTrashPrefPanes];
}

+ (void)removeLaunchAgents {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSMutableOrderedSet<NSString *> *labels = [NSMutableOrderedSet orderedSetWithArray:LegacyLabels()];
    for (NSString *path in LegacyAgentPaths()) {
        if (![fm fileExistsAtPath:path])
            continue;
        // Unload whatever label the file has, even one not in the table.
        NSString *label = [NSDictionary dictionaryWithContentsOfFile:path][@"Label"];
        if ([label isKindOfClass:[NSString class]])
            [labels addObject:label];
        NSError *error = nil;
        if ([fm removeItemAtPath:path error:&error])
            os_log_info(JTLogLifecycle(), "Removed legacy LaunchAgent %{public}@", path);
        else
            os_log_error(JTLogLifecycle(), "Could not remove legacy LaunchAgent %{public}@: %{public}@", path, error);
    }
    NSString *ownLabel = OwnJobLabel();
    for (NSString *label in labels) {
        // Booting out our own job would terminate us; that happens at Quit.
        if (![label isEqualToString:ownLabel])
            Bootout(label);
    }
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
// 2.x added itself as a login item. LSSharedFileList is deprecated, but it
// still lists and removes these items on macOS 27.
+ (void)removeLoginItems {
    LSSharedFileListRef list = LSSharedFileListCreate(NULL, kLSSharedFileListSessionLoginItems, NULL);
    if (!list)
        return;
    UInt32 seed;
    NSArray *items = CFBridgingRelease(LSSharedFileListCopySnapshot(list, &seed));
    for (id item in items) {
        LSSharedFileListItemRef itemRef = (__bridge LSSharedFileListItemRef)item;
        NSURL *url = CFBridgingRelease(LSSharedFileListItemCopyResolvedURL(itemRef, 0, NULL));
        if ([url.path containsString:@"/Jitouch.prefPane/"]) {
            LSSharedFileListItemRemove(list, itemRef);
            os_log_info(JTLogLifecycle(), "Removed legacy login item %{public}@", url.path);
        }
    }
    CFRelease(list);
}
#pragma clang diagnostic pop

// Copies started by a login item, or by hand, outlive the cleanup above.
// Unloading their agents has already stopped the launchd-run ones.
+ (void)quitLegacyApps {
    for (NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:kLegacyBundleID]) {
        os_log_info(JTLogLifecycle(), "Quitting legacy Jitouch at %{public}@", app.bundleURL.path);
        [app terminate];
    }
}

// The old preference pane reinstalls its LaunchAgent and runs "killall
// Jitouch", which would also quit this app, whenever it is opened.
+ (void)offerToTrashPrefPanes {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSArray *kept = [defaults stringArrayForKey:kDeclinedPrefPanes] ?: @[];
    for (NSString *path in LegacyPrefPanePaths()) {
        if (![NSFileManager.defaultManager fileExistsAtPath:path] || [kept containsObject:path])
            continue;

        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Move the old Jitouch preference pane to the Trash?";
        alert.informativeText = [NSString stringWithFormat:
            @"An earlier version of Jitouch is still installed at %@. "
            @"Opening it would start the old version again and quit this one.", path];
        [alert addButtonWithTitle:@"Move to Trash"];
        [alert addButtonWithTitle:@"Keep"];
        [NSApp activateIgnoringOtherApps:YES];
        if ([alert runModal] != NSAlertFirstButtonReturn) {
            kept = [kept arrayByAddingObject:path];
            [defaults setObject:kept forKey:kDeclinedPrefPanes];
            continue;
        }

        NSURL *url = [NSURL fileURLWithPath:path];
        [NSWorkspace.sharedWorkspace recycleURLs:@[url] completionHandler:^(NSDictionary *newURLs, NSError *error) {
            if (!error) {
                os_log_info(JTLogLifecycle(), "Moved legacy preference pane %{public}@ to the Trash", path);
                return;
            }
            // /Library needs an administrator; let the user do it in Finder.
            os_log_error(JTLogLifecycle(), "Could not move %{public}@ to the Trash: %{public}@", path, error);
            [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[url]];
        }];
    }
}

+ (void)unloadOwnLegacyJob {
    NSString *ownLabel = OwnJobLabel();
    if (ownLabel && [LegacyLabels() containsObject:ownLabel])
        Bootout(ownLabel);
}

@end
