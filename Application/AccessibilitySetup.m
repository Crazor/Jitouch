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

#import "AccessibilitySetup.h"
#import "InputWatchdog.h"

static const CGFloat kTextWidth = 440;

static NSWindow *window;
static NSTextField *stepsLabel;

// The pane's name in System Settings on the running macOS.
static NSString *PaneName(void) {
    if (@available(macOS 27.3, *))
        return @"System & App Protection Override";
    if (@available(macOS 27.0, *))
        return @"Device Control and Data Access";
    return @"Accessibility";
}

static NSString *Steps(InputWatchdogAccess access) {
    NSString *pane = PaneName();
    if (@available(macOS 27.3, *)) {
        if (access == InputWatchdogAccessPartial)
            return [NSString stringWithFormat:
                @"Jitouch may control only some apps, but gestures work in every app.\n\n"
                @"1. Click Open System Settings.\n"
                @"2. In %@, select Jitouch and turn on “Control Your Entire Mac and All Apps”.", pane];
        return [NSString stringWithFormat:
            @"1. Click Open System Settings.\n"
            @"2. In %@, click + and choose Jitouch under Recently Requested.\n"
            @"3. Click “Override System Protections”. “Choose Apps” isn’t enough, because gestures work in every app.\n"
            @"4. Click OK on each item, then click “Allow System & App Protection Override”.\n"
            @"5. Optional: to get rid of the permanent notice that Jitouch controls your Mac, click ⓘ next to Jitouch and turn off Live Activity.", pane];
    }
    return [NSString stringWithFormat:
        @"1. Click Open System Settings.\n"
        @"2. In %@, turn on Jitouch. If it isn’t in the list, click + and choose Jitouch.", pane];
}

static NSTextField *Label(NSString *text, NSFont *font) {
    NSTextField *label = [NSTextField wrappingLabelWithString:text];
    label.font = font;
    label.preferredMaxLayoutWidth = kTextWidth;
    label.selectable = NO;
    return label;
}

void JTHideDockIconUnlessWindowsRemain(NSWindow *closing) {
    for (NSWindow *other in NSApp.windows)
        if (other != closing && other.visible && (other.styleMask & NSWindowStyleMaskTitled))
            return;
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
}

@implementation AccessibilitySetup

+ (void)show {
    if (!window)
        [self makeWindow];
    stepsLabel.stringValue = Steps(InputWatchdog.accessibilityAccess);
    [window center];
    // A Dock icon and a place in Cmd-Tab while the window is open, as for
    // the preferences window.
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    [NSApp activateIgnoringOtherApps:YES];
    [window makeKeyAndOrderFront:nil];
}

+ (void)makeWindow {
    window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, kTextWidth + 40, 200)
                                         styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                           backing:NSBackingStoreBuffered
                                             defer:YES];
    window.title = @"Set Up Jitouch";
    window.releasedWhenClosed = NO;

    NSImageView *icon = [NSImageView imageViewWithImage:NSApp.applicationIconImage];
    [icon.widthAnchor constraintEqualToConstant:64].active = YES;
    [icon.heightAnchor constraintEqualToConstant:64].active = YES;

    NSTextField *title = Label([NSString stringWithFormat:@"Jitouch needs %@ permission", PaneName()],
                               [NSFont boldSystemFontOfSize:NSFont.systemFontSize + 2]);
    NSTextField *why = Label(@"Jitouch needs it to see clicks and scrolls in every app, and to send the "
                             @"keystrokes, clicks and window actions you assign to gestures.",
                             [NSFont systemFontOfSize:NSFont.systemFontSize]);
    stepsLabel = Label(@"", [NSFont systemFontOfSize:NSFont.systemFontSize]);
    NSTextField *notes = Label(@"macOS warns that apps with this permission can access all your data. "
                               @"That is what any such app could do, not what Jitouch does.\n\n"
                               @"If Jitouch is already turned on and this window stays open, select Jitouch, "
                               @"click −, and add it again.",
                               [NSFont systemFontOfSize:NSFont.smallSystemFontSize]);
    notes.textColor = NSColor.secondaryLabelColor;

    NSButton *later = [NSButton buttonWithTitle:@"Later" target:window action:@selector(performClose:)];
    later.keyEquivalent = @"\e";
    NSButton *open = [NSButton buttonWithTitle:@"Open System Settings" target:self action:@selector(openSettings:)];
    open.keyEquivalent = @"\r";
    NSStackView *buttons = [NSStackView stackViewWithViews:@[later, open]];

    NSStackView *stack = [NSStackView stackViewWithViews:@[icon, title, why, stepsLabel, notes, buttons]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 12;
    stack.edgeInsets = NSEdgeInsetsMake(20, 20, 20, 20);
    [stack setCustomSpacing:20 afterView:notes];
    [buttons.trailingAnchor constraintEqualToAnchor:stack.trailingAnchor constant:-20].active = YES;
    window.contentView = stack;

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(accessibilityChanged:)
                                               name:InputWatchdogAccessibilityDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(windowWillClose:)
                                               name:NSWindowWillCloseNotification object:window];
}

+ (void)windowWillClose:(NSNotification *)notification {
    JTHideDockIconUnlessWindowsRemain(window);
}

+ (void)openSettings:(id)sender {
    // On macOS 27.3 the request shows nothing, but it is what lists Jitouch
    // under + → Recently Requested. Earlier versions show their prompt the
    // first time and add Jitouch to the list, switched off.
    AXIsProcessTrustedWithOptions((CFDictionaryRef)@{(__bridge id)kAXTrustedCheckOptionPrompt: @YES});
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:
        @"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
}

+ (void)accessibilityChanged:(NSNotification *)notification {
    if (InputWatchdog.accessibilityTrusted)
        [window close];
    else
        stepsLabel.stringValue = Steps(InputWatchdog.accessibilityAccess);
}

@end
