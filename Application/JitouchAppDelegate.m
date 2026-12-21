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
#import "AccessibilitySetup.h"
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
    [theMenu insertItemWithTitle:@"Debug: Show Setup Window" action:@selector(showAccessibilitySetup:) keyEquivalent:@"" atIndex:5];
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

// The logo with an orange warning triangle in its bottom-right corner, for
// while Jitouch lacks the permission. A template image can only be one
// color, so the logo is drawn in the menu bar's text color by hand: the
// drawing handler runs again for each appearance.
static NSImage *WithWarningBadge(NSImage *logo) {
    NSImageSymbolConfiguration *config =
        [[NSImageSymbolConfiguration configurationWithPointSize:7 weight:NSFontWeightBold]
            configurationByApplyingConfiguration:
                [NSImageSymbolConfiguration configurationWithPaletteColors:@[NSColor.whiteColor, NSColor.systemOrangeColor]]];
    NSImage *badge = [[NSImage imageWithSystemSymbolName:@"exclamationmark.triangle.fill"
                                accessibilityDescription:nil] imageWithSymbolConfiguration:config];
    NSSize size = logo.size;
    NSImage *image = [NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [logo drawInRect:rect];
        [NSColor.labelColor set];
        NSRectFillUsingOperation(rect, NSCompositingOperationSourceAtop);
        NSSize b = badge.size;
        NSRect badgeRect = NSMakeRect(size.width - b.width, 0, b.width, b.height);
        // Clear a margin around the triangle so it reads apart from the logo.
        for (CGFloat dx = -1; dx <= 1; dx += 0.5)
            for (CGFloat dy = -1; dy <= 1; dy += 0.5)
                [badge drawInRect:NSOffsetRect(badgeRect, dx, dy) fromRect:NSZeroRect
                        operation:NSCompositingOperationDestinationOut fraction:1];
        [badge drawInRect:badgeRect];
        return YES;
    }];
    image.accessibilityDescription = @"Jitouch needs permission";
    return image;
}

- (void)updateIconImage {
    NSImage *img = [NSImage imageNamed:enAll ? @"logosmall" : @"logosmalloff"];
    if (InputWatchdog.accessibilityTrusted)
        img.template = YES;
    else
        img = WithWarningBadge(img);
    [theItem setImage:img];
}

- (void)showAccessibilitySetup:(id)sender {
    [AccessibilitySetup show];
}

// Shows "Set Up Permission…" at the top of the menu while Jitouch
// lacks the permission, and removes it once granted.
- (void)updatePermissionItem {
    BOOL missing = !InputWatchdog.accessibilityTrusted;
    NSMenuItem *item = [theMenu itemWithTag:kPermissionItemTag];
    if (missing && !item) {
        item = [[NSMenuItem alloc] initWithTitle:@"Set Up Permission…"
                                          action:@selector(showAccessibilitySetup:) keyEquivalent:@""];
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


- (void)applicationDidFinishLaunching:(NSNotification *)aNotification {
    [LegacyCleanup run];
    [LoginItem enableOnFirstLaunch];

    preferencesWindowController = [[JitouchPref alloc] init];
    
    [Settings loadSettings];

    [self refreshMenu];

    // Move this task to prefpane instead. Starting at Sierra
    //[self addJitouchToLoginItems];

    cursorWindow = [[CursorWindow alloc] init];

    gesture = [[Gesture alloc] init];
    [InputWatchdog startWithGesture:gesture];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(accessibilityChanged:)
                                                 name:InputWatchdogAccessibilityDidChangeNotification object:nil];
    [self refreshMenu];
    if (!InputWatchdog.accessibilityTrusted)
        [AccessibilitySetup show];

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
