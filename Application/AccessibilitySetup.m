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

static const CGFloat kTextWidth = 460;
static const CGFloat kMarkerWidth = 22;

static NSWindow *window;
static NSStackView *stepsView;
static NSButton *laterButton, *resetButton, *openButton;
static NSTextField *stepsHeading;
static NSTimer *liveActivityTimer;
// The user reset a stale entry while the window was open.
static BOOL didReset;
// What the window shows: 1 remove the old entry, 2 the steps in System
// Settings, 3 allowed (the Live Activity hint), 4 all set.
static int shownStage;

// macOS 27.3 shows a Live Activity, and keeps a notice in the menu bar,
// while an app with the permission controls other apps. Settings lists the
// apps whose Live Activity is turned off in this key; apps can read it, not
// change it.
static BOOL ShowsLiveActivity(void) {
    if (@available(macOS 27.3, *)) {
        CFStringRef domain = CFSTR("com.apple.universalaccess");
        CFPreferencesAppSynchronize(domain);
        NSArray *hidden = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("APIUsageLiveActivityHiddenClients"), domain));
        return ![hidden isKindOfClass:NSArray.class] || ![hidden containsObject:NSBundle.mainBundle.bundleIdentifier];
    }
    return NO;
}

// The pane's name in System Settings on the running macOS.
static NSString *PaneName(void) {
    if (@available(macOS 27.3, *))
        return @"System & App Protection Override";
    if (@available(macOS 27.0, *))
        return @"Device Control and Data Access";
    return @"Accessibility";
}

// Steps for the running macOS. Text between asterisks names a control in
// System Settings and is shown in bold.
static NSArray<NSString *> *Steps(InputWatchdogAccess access) {
    NSString *pane = PaneName();
    NSString *open = @"Click *Open System Settings* below.";
    if (@available(macOS 27.3, *)) {
        if (access == InputWatchdogAccessPartial)
            return @[open,
                     [NSString stringWithFormat:@"In *%@*, select Jitouch and turn on "
                                                @"*Control Your Entire Mac and All Apps*.", pane]];
        return @[open,
                 [NSString stringWithFormat:@"In *%@*, click *+* and choose Jitouch under *Recently Requested*.", pane],
                 @"Click *Override System Protections*. *Choose Apps* isn’t enough, because gestures work in every app.",
                 @"Click *OK* on each item, then *Allow System & App Protection Override*."];
    }
    return @[open,
             [NSString stringWithFormat:@"In *%@*, turn on Jitouch. If it isn’t in the list, click *+* and choose Jitouch.", pane]];
}

static NSAttributedString *Styled(NSString *text, NSFont *font, NSColor *color) {
    NSFont *bold = [NSFontManager.sharedFontManager convertFont:font toHaveTrait:NSBoldFontMask];
    NSMutableAttributedString *result = [[NSMutableAttributedString alloc] init];
    NSArray<NSString *> *parts = [text componentsSeparatedByString:@"*"];
    for (NSUInteger i = 0; i < parts.count; i++)
        [result appendAttributedString:[[NSAttributedString alloc] initWithString:parts[i] attributes:@{
            NSFontAttributeName: i % 2 ? bold : font,
            NSForegroundColorAttributeName: color,
        }]];
    return result;
}

static NSTextField *Label(NSString *text, NSFont *font, NSColor *color, CGFloat width) {
    NSTextField *label = [NSTextField wrappingLabelWithString:@""];
    label.attributedStringValue = Styled(text, font, color);
    label.preferredMaxLayoutWidth = width;
    label.selectable = NO;
    [label.widthAnchor constraintEqualToConstant:width].active = YES;
    return label;
}

static NSTextField *Heading(NSString *text) {
    return Label(text, [NSFont boldSystemFontOfSize:NSFont.systemFontSize], NSColor.labelColor, kTextWidth);
}

// One list entry: a number or bullet in its own column, the text indented
// after it on every line.
static NSStackView *Row(NSString *marker, NSString *text, NSFont *font, NSColor *color) {
    NSTextField *mark = Label(marker, font, color, kMarkerWidth);
    mark.alignment = NSTextAlignmentRight;
    NSStackView *row = [NSStackView stackViewWithViews:@[mark, Label(text, font, color, kTextWidth - kMarkerWidth - 8)]];
    row.alignment = NSLayoutAttributeFirstBaseline;
    row.spacing = 8;
    return row;
}

static NSView *Separator(void) {
    NSBox *line = [[NSBox alloc] init];
    line.boxType = NSBoxSeparator;
    [line.widthAnchor constraintEqualToConstant:kTextWidth].active = YES;
    return line;
}

static void FillSteps(InputWatchdogAccess access) {
    for (NSView *view in stepsView.arrangedSubviews.copy)
        [stepsView removeView:view];
    NSFont *font = [NSFont systemFontOfSize:NSFont.systemFontSize];
    BOOL allowed = access == InputWatchdogAccessFull;
    shownStage = allowed ? (ShowsLiveActivity() ? 3 : 4) : InputWatchdog.accessibilityEntryDenied ? 1 : 2;
    stepsHeading.stringValue = allowed ? @"Jitouch is allowed" : @"How to allow it";
    laterButton.title = allowed ? @"Done" : @"Later";
    if (allowed) {
        resetButton.hidden = YES;
        resetButton.keyEquivalent = @"";
        openButton.keyEquivalent = @"";
        laterButton.keyEquivalent = @"\r";
        if (shownStage == 4) {
            stepsHeading.stringValue = @"You’re all set";
            openButton.hidden = YES;
            [stepsView addArrangedSubview:Label(@"Jitouch is set up and ready to use. Your gestures work in every app. "
                                                @"You can close System Settings now.",
                                                font, NSColor.labelColor, kTextWidth)];
            return;
        }
        openButton.hidden = NO;
        [stepsView addArrangedSubview:Label(@"Your gestures work now.", font, NSColor.labelColor, kTextWidth)];
        [stepsView addArrangedSubview:Label(@"macOS keeps a notice in the menu bar while Jitouch controls your Mac. "
                                            @"To turn it off, click *Open System Settings*, click *ⓘ* next to Jitouch, "
                                            @"and turn off *Live Activity*.", font, NSColor.labelColor, kTextWidth)];
        return;
    }
    laterButton.keyEquivalent = @"\e";

    // Stage 1 of 2: remove the stale entry. System Settings comes after.
    if (InputWatchdog.accessibilityEntryDenied) {
        stepsHeading.stringValue = @"Step 1 of 2: Remove the old entry";
        [stepsView addArrangedSubview:Label([NSString stringWithFormat:
            @"Jitouch is already in the list in *%@*, but macOS doesn’t let it work. That happens when Jitouch "
            @"was updated or rebuilt, or when it’s switched off there.", PaneName()], font, NSColor.labelColor, kTextWidth)];
        resetButton.hidden = NO;
        openButton.keyEquivalent = @"";
        if (!didReset) {
            [stepsView addArrangedSubview:Label(@"Click *Reset Permission* to remove Jitouch’s old entry. "
                                                @"Then add Jitouch again in step 2.", font, NSColor.labelColor, kTextWidth)];
            resetButton.enabled = YES;
            resetButton.keyEquivalent = @"\r";
            openButton.hidden = YES;
            return;
        }
        // Normally step 2 follows within a second. If macOS keeps the entry,
        // the user can remove it by hand.
        NSString *byHand = @"select Jitouch and click *−*";
        [stepsView addArrangedSubview:Label(@"Removing the old entry…", font, NSColor.secondaryLabelColor, kTextWidth)];
        [stepsView addArrangedSubview:Label([NSString stringWithFormat:
            @"If this window doesn’t move on to step 2, remove the entry yourself: click *Open System Settings*, "
            @"then in *%@*, %@.", PaneName(), byHand], font, NSColor.labelColor, kTextWidth)];
        resetButton.enabled = NO;
        resetButton.keyEquivalent = @"";
        openButton.hidden = NO;
        return;
    }

    resetButton.hidden = YES;
    resetButton.keyEquivalent = @"";
    openButton.hidden = NO;
    openButton.keyEquivalent = @"\r";
    if (didReset) {
        stepsHeading.stringValue = @"Step 2 of 2: Allow Jitouch again";
        [stepsView addArrangedSubview:Label(@"✓ The old entry is removed.", font, NSColor.systemGreenColor, kTextWidth)];
    }
    if (access == InputWatchdogAccessPartial)
        [stepsView addArrangedSubview:Label(@"Jitouch may control only some apps, but gestures work in every app.",
                                            font, NSColor.labelColor, kTextWidth)];
    NSArray<NSString *> *steps = Steps(access);
    for (NSUInteger i = 0; i < steps.count; i++)
        [stepsView addArrangedSubview:Row([NSString stringWithFormat:@"%lu.", i + 1], steps[i], font, NSColor.labelColor)];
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
    FillSteps(InputWatchdog.accessibilityAccess);
    if (shownStage == 3)
        [self watchLiveActivity];
    [window center];
    // A Dock icon and a place in Cmd-Tab while the window is open, as for
    // the preferences window.
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    [NSApp activateIgnoringOtherApps:YES];
    [window makeKeyAndOrderFront:nil];
}

+ (void)makeWindow {
    window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, kTextWidth + 48, 200)
                                         styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                           backing:NSBackingStoreBuffered
                                             defer:YES];
    window.title = @"Set Up Jitouch";
    window.releasedWhenClosed = NO;

    NSFont *body = [NSFont systemFontOfSize:NSFont.systemFontSize];

    // Header: icon, title and why.
    NSImageView *icon = [NSImageView imageViewWithImage:NSApp.applicationIconImage];
    [icon.widthAnchor constraintEqualToConstant:56].active = YES;
    [icon.heightAnchor constraintEqualToConstant:56].active = YES;
    CGFloat headerWidth = kTextWidth - 56 - 12;
    NSStackView *headerText = [NSStackView stackViewWithViews:@[
        Label([NSString stringWithFormat:@"Jitouch needs the %@ permission", PaneName()],
              [NSFont boldSystemFontOfSize:NSFont.systemFontSize + 3], NSColor.labelColor, headerWidth),
        Label(@"It lets Jitouch see clicks and scrolls in every app, and send the keystrokes, clicks "
              @"and window actions you assign to gestures.", body, NSColor.secondaryLabelColor, headerWidth),
    ]];
    headerText.orientation = NSUserInterfaceLayoutOrientationVertical;
    headerText.alignment = NSLayoutAttributeLeading;
    headerText.spacing = 4;
    NSStackView *header = [NSStackView stackViewWithViews:@[icon, headerText]];
    header.alignment = NSLayoutAttributeCenterY;
    header.spacing = 12;

    stepsView = [[NSStackView alloc] init];
    stepsView.orientation = NSUserInterfaceLayoutOrientationVertical;
    stepsView.alignment = NSLayoutAttributeLeading;
    stepsView.spacing = 8;

    laterButton = [NSButton buttonWithTitle:@"Later" target:window action:@selector(performClose:)];
    stepsHeading = Heading(@"");
    resetButton = [NSButton buttonWithTitle:@"Reset Permission" target:self action:@selector(resetPermission:)];
    openButton = [NSButton buttonWithTitle:@"Open System Settings" target:self action:@selector(openSettings:)];
    NSStackView *buttons = [NSStackView stackViewWithViews:@[laterButton, resetButton, openButton]];

    NSStackView *stack = [NSStackView stackViewWithViews:@[
        header, Separator(), stepsHeading, stepsView, buttons]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 12;
    stack.edgeInsets = NSEdgeInsetsMake(20, 24, 20, 24);
    [stack setCustomSpacing:16 afterView:header];
    [stack setCustomSpacing:20 afterView:stepsView];
    [buttons.trailingAnchor constraintEqualToAnchor:stack.trailingAnchor constant:-24].active = YES;
    window.contentView = stack;

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(accessibilityChanged:)
                                               name:InputWatchdogAccessibilityDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(windowWillClose:)
                                               name:NSWindowWillCloseNotification object:window];
}

+ (void)windowWillClose:(NSNotification *)notification {
    didReset = NO;
    [liveActivityTimer invalidate];
    liveActivityTimer = nil;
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

// Removes the entry macOS keeps for an earlier signature, so Jitouch can be
// added again. Only on the user's click: a reset also takes away a working
// permission, and macOS does not prompt again after it.
+ (void)resetPermission:(id)sender {
    didReset = YES;
    FillSteps(InputWatchdog.accessibilityAccess);
#ifdef DEBUG
    // To see the fallback: defaults write app.jitouch.Jitouch.debug JTDebugSkipReset -bool YES
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"JTDebugSkipReset"]) {
        os_log(LogLifecycle(), "JTDebugSkipReset is set; not resetting.");
        return;
    }
#endif
    NSString *bundleID = NSBundle.mainBundle.bundleIdentifier;
    for (NSString *service in @[@"Accessibility", @"PostEvent"]) {
        NSTask *task = [[NSTask alloc] init];
        task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/tccutil"];
        task.arguments = @[@"reset", service, bundleID];
        task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
        NSError *error = nil;
        if (![task launchAndReturnError:&error]) {
            os_log_error(LogLifecycle(), "Could not run tccutil: %{public}@", error);
            return;
        }
        [task waitUntilExit];
        os_log(LogLifecycle(), "Reset the %{public}@ permission for %{public}@ (status %d).",
               service, bundleID, task.terminationStatus);
    }
    // The watchdog sees the entry gone, at once or within a second, and
    // its notification moves the window on to step 2.
    [InputWatchdog checkAccessibilityNow];
}

+ (void)accessibilityChanged:(NSNotification *)notification {
    if (!window.visible)
        return;
    [self refresh];
}

+ (void)refresh {
    int previousStage = shownStage;
    FillSteps(InputWatchdog.accessibilityAccess);
    if (shownStage == 3)
        [self watchLiveActivity];
    // The user is in System Settings when the old entry goes away, the
    // permission is granted or the Live Activity is turned off: bring the
    // window back for what comes next.
    if (shownStage > previousStage) {
        [NSApp activateIgnoringOtherApps:YES];
        [window makeKeyAndOrderFront:nil];
    }
}

// Once Jitouch is allowed, the window points out the Live Activity, and
// says that all is set once it is turned off.
+ (void)watchLiveActivity {
    if (liveActivityTimer)
        return;
    liveActivityTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
        if (ShowsLiveActivity())
            return;
        [timer invalidate];
        liveActivityTimer = nil;
        [AccessibilitySetup refresh];
    }];
}

@end
