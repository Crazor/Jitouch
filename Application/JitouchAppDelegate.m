/*
 * This file is part of Jitouch.
 *
 * Copyright 2021 Sukolsak Sakshuwong
 * Copyright 2021 Supasorn Suwajanakorn
 * Copyright 2021 Aaron Kollasch
 * Copyright 2021-2022 Daniel Herrmann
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

#import "JitouchAppDelegate.h"
#import "JitouchPref.h"
#import "Settings.h"
#import "Gesture.h"
#import "CursorWindow.h"
#import "TouchVisualizer.h"
#import "LoginItem.h"
#import "LegacyCleanup.h"
#import "InputWatchdog.h"
#import <Carbon/Carbon.h>
#import <CoreFoundation/CFPreferences.h>

// Tags of the menu entries shown while the Accessibility permission is missing.
enum { kPermissionItemTag = 1, kPermissionSeparatorTag = 2 };

CursorWindow *cursorWindow;

@implementation JitouchAppDelegate

@synthesize window;

#pragma mark - Menu

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item.action == @selector(toggleLaunchAtLogin:))
        item.state = LoginItem.enabled ? NSControlStateValueOn : NSControlStateValueOff;
    return YES;
}

- (void)showIcon {
    theMenu = [[NSMenu alloc] initWithTitle:@"Contextual Menu"];

    if (enAll)
        [theMenu insertItemWithTitle:@"Turn Jitouch Off" action:@selector(switchChange:) keyEquivalent:@"" atIndex:0];
    else
        [theMenu insertItemWithTitle:@"Turn Jitouch On" action:@selector(switchChange:) keyEquivalent:@"" atIndex:0];

    //[theMenu insertItem:[NSMenuItem separatorItem] atIndex:1];
    [theMenu insertItemWithTitle:@"Open Preferences..." action:@selector(preferences:) keyEquivalent:@"" atIndex:1];
    [theMenu insertItemWithTitle:@"Launch at Login" action:@selector(toggleLaunchAtLogin:) keyEquivalent:@"" atIndex:2];
    [theMenu insertItem:[NSMenuItem separatorItem] atIndex:3];
    [theMenu insertItemWithTitle:@"Quit Jitouch" action:@selector(quit:) keyEquivalent:@"" atIndex:4];
#ifdef DEBUG
    [theMenu insertItemWithTitle:@"Show Touch Visualizer" action:@selector(showTouchVisualizer:) keyEquivalent:@"" atIndex:2];
    [theMenu insertItemWithTitle:@"Debug: Disable Event Tap" action:@selector(debugDisableEventTap:) keyEquivalent:@"" atIndex:3];
    [theMenu insertItemWithTitle:@"Debug: Stop Multitouch Devices" action:@selector(debugStopDevices:) keyEquivalent:@"" atIndex:4];
#endif

    NSStatusBar *bar = [NSStatusBar systemStatusBar];
    theItem = [bar statusItemWithLength:NSVariableStatusItemLength];
    [self updateIconImage];
    [theItem setHighlightMode:YES];
    [theItem setMenu:theMenu];
}

- (void)hideIcon {
    [[NSStatusBar systemStatusBar] removeStatusItem:theItem];
    theItem = nil;
}

- (void)updateIconImage {
    if (enAll && InputWatchdog.accessibilityTrusted) {
        NSImage *img = [NSImage imageNamed:@"logosmall"];
        [img setTemplate:YES];
        [theItem setImage:img];
    } else {
        NSImage *img = [NSImage imageNamed:@"logosmalloff"];
        [img setTemplate:YES];
        [theItem setImage:img];
    }
}

- (void)openAccessibilitySettings:(id)sender {
    // Asking with the prompt option is what adds Jitouch to the
    // Accessibility list; the settings pane alone shows only apps that
    // already asked.
    AXIsProcessTrustedWithOptions((CFDictionaryRef)@{(__bridge id)kAXTrustedCheckOptionPrompt: @YES});
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:
        @"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
}

// Shows "Allow Accessibility Access…" at the top of the menu while Jitouch
// lacks the permission, and removes it once granted.
- (void)updatePermissionItem {
    BOOL missing = !InputWatchdog.accessibilityTrusted;
    NSMenuItem *item = [theMenu itemWithTag:kPermissionItemTag];
    if (missing && !item) {
        item = [[NSMenuItem alloc] initWithTitle:@"Allow Accessibility Access…"
                                          action:@selector(openAccessibilitySettings:) keyEquivalent:@""];
        item.tag = kPermissionItemTag;
        NSMenuItem *separator = [NSMenuItem separatorItem];
        separator.tag = kPermissionSeparatorTag;
        [theMenu insertItem:separator atIndex:0];
        [theMenu insertItem:item atIndex:0];
    } else if (!missing && item) {
        [theMenu removeItem:item];
        [theMenu removeItem:[theMenu itemWithTag:kPermissionSeparatorTag]];
    }
}

- (void)preferences:(id)sender  {
    [preferencesWindowController showWindow:nil];
    [NSApp activateIgnoringOtherApps:YES];
}


#ifdef DEBUG
- (void)showTouchVisualizer:(id)sender {
    [[TouchVisualizer shared] showWindow];
}

- (void)debugDisableEventTap:(id)sender {
    [gesture debugDisableEventTap];
}

- (void)debugStopDevices:(id)sender {
    [gesture debugStopDevices];
}
#endif

- (void)toggleLaunchAtLogin:(id)sender {
    [LoginItem setEnabled:!LoginItem.enabled];
}

- (void)quit:(id)sender {
    [LegacyCleanup unloadOwnLegacyJob];
    [NSApp terminate: sender];
}

- (void)refreshMenu {
    if (theItem == nil && [[settings objectForKey:@"ShowIcon"] intValue] == 1){
        [self showIcon];
    } else if (theItem != nil && [[settings objectForKey:@"ShowIcon"] intValue] == 0){
        [self hideIcon];
    }
    if (theItem) {
        NSMenuItem *toggle = [theMenu itemAtIndex:[theMenu indexOfItemWithTarget:nil andAction:@selector(switchChange:)]];
        toggle.title = enAll ? @"Turn Jitouch Off" : @"Turn Jitouch On";
        [self updatePermissionItem];
        [self updateIconImage];
    }
}

- (void)switchChange:(id)sender {
    enAll = !enAll;
    [self saveSettings];
    [Settings noteSettingsUpdated];
}

#pragma mark - Settings

- (void)saveSettings {
    [Settings setKey:@"enAll" withInt:enAll];
}

- (void)settingsUpdated:(NSNotification *)aNotification {
    [self refreshMenu];

    if (!enAll)
        turnOffGestures();
}

#pragma mark - Initialization


- (void)checkAXAPIwithPrompt:(BOOL) prompt andReset:(BOOL) reset {
    if (!AXIsProcessTrustedWithOptions((CFDictionaryRef)@{(__bridge id)kAXTrustedCheckOptionPrompt: @(prompt)})) {
        if (reset) {
            os_log_info(LogLifecycle(), "Resetting TCC permissions...");
            NSArray *identifiers = @[
                @"com.jitouch.Jitouch",
                [NSBundle mainBundle].bundleIdentifier
            ];
            for (NSString *identifier in identifiers) {
                NSArray *resetArgs = [NSArray arrayWithObjects:
                                          @"reset",
                                          @"All",
                                          identifier,
                                          nil
                                     ];
                NSTask *resetTask = [NSTask launchedTaskWithLaunchPath:@"/usr/bin/tccutil" arguments:resetArgs];
                [resetTask waitUntilExit];
            }
            [self checkAXAPIwithPrompt:YES andReset:NO];
        }
    }
}

- (void)applicationDidFinishLaunching:(NSNotification *)aNotification {
    [LegacyCleanup run];
    [LoginItem enableOnFirstLaunch];

    preferencesWindowController = [[JitouchPref alloc] init];
    
    [Settings loadSettings];

    [self refreshMenu];

    // Move this task to prefpane instead. Starting at Sierra
    //[self addJitouchToLoginItems];

    cursorWindow = [[CursorWindow alloc] init];


    [self checkAXAPIwithPrompt:NO andReset:YES];
    
    gesture = [[Gesture alloc] init];
    [InputWatchdog startWithGesture:gesture];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(accessibilityChanged:)
                                                 name:InputWatchdogAccessibilityDidChangeNotification object:nil];
    [self refreshMenu];

    //[self showIcon];

    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver:self selector:@selector(wokeUp:) name:NSWorkspaceDidWakeNotification object: NULL];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(settingsUpdated:) name:JTSettingsDidChangeNotification object:nil];

}

- (void)accessibilityChanged:(NSNotification *)aNotification {
    [self refreshMenu];
}

- (void)wokeUp:(NSNotification *)aNotification {
    os_log_info(LogLifecycle(), "Woke up.");
    [self reload];
}

- (void)reload {
    [gesture reload];
}

#pragma mark -

@end
