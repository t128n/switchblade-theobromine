#import <Cocoa/Cocoa.h>

#include "ui.h"

static NSString *text(const uint8_t *bytes, size_t len) {
    return [[NSString alloc] initWithBytes:bytes length:len encoding:NSUTF8StringEncoding] ?: @"";
}

// False over SSH or before login, where AppKit would abort the process.
static bool start_app(void) {
    static bool started = false;
    if (started) return true;
    CFDictionaryRef session = CGSessionCopyCurrentDictionary();
    if (!session) return false;
    CFRelease(session);
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    [NSApp finishLaunching];
    started = true;
    return true;
}

static NSImage *cup(bool filled, CGFloat size) {
    NSImage *image = [NSImage imageWithSystemSymbolName:filled ? @"cup.and.saucer.fill" : @"cup.and.saucer"
                               accessibilityDescription:@"Keep Awake"];
    NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:size
                                                                                         weight:NSFontWeightRegular];
    return [image imageWithSymbolConfiguration:config];
}

// Handles events until `end`, or until `done` says so. Code that changes the answer of `done` calls
// `wake`, because waiting for an event does not notice it.
static void wake(void) {
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0 timestamp:0
                                    windowNumber:0 context:nil subtype:0 data1:0 data2:0]
             atStart:NO];
}

static void run_until(NSDate *end, bool (^done)(void)) {
    while (!done() && end.timeIntervalSinceNow > 0) {
        @autoreleasepool {
            NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:end inMode:NSDefaultRunLoopMode dequeue:YES];
            if (event) [NSApp sendEvent:event];
        }
    }
}

static NSTextField *label(NSString *string, NSFont *font, NSColor *color) {
    NSTextField *field = [NSTextField labelWithString:string];
    field.font = font;
    field.textColor = color;
    field.alignment = NSTextAlignmentCenter;
    return field;
}

int32_t theobromine_announce(const uint8_t *title, size_t title_len, const uint8_t *detail, size_t detail_len, int32_t awake) {
    @autoreleasepool {
        if (!start_app()) return THEOBROMINE_NO_UI;
        NSString *title_text = text(title, title_len), *detail_text = text(detail, detail_len);

        NSImageView *icon = [NSImageView imageViewWithImage:cup(awake != 0, 52)];
        icon.contentTintColor = awake ? NSColor.systemOrangeColor : NSColor.secondaryLabelColor;
        NSStackView *stack = [NSStackView stackViewWithViews:@[
            icon,
            label(title_text, [NSFont systemFontOfSize:22 weight:NSFontWeightSemibold], NSColor.labelColor),
            label(detail_text, [NSFont systemFontOfSize:14], NSColor.secondaryLabelColor),
        ]];
        stack.orientation = NSUserInterfaceLayoutOrientationVertical;
        stack.spacing = 6;
        [stack setCustomSpacing:12 afterView:icon];
        stack.edgeInsets = NSEdgeInsetsMake(24, 32, 24, 32);

        NSSize size = stack.fittingSize;
        size.width = MAX(size.width, 280);
        NSRect frame = {.size = size};
        NSScreen *screen = NSScreen.mainScreen;
        for (NSScreen *s in NSScreen.screens) {
            if (NSMouseInRect(NSEvent.mouseLocation, s.frame, NO)) screen = s;
        }
        NSRect area = screen.visibleFrame;
        frame.origin = NSMakePoint(round(NSMidX(area) - size.width / 2), round(NSMinY(area) + area.size.height * 0.18));

        NSPanel *panel = [[NSPanel alloc] initWithContentRect:frame
                                                    styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                                                      backing:NSBackingStoreBuffered
                                                        defer:NO];
        panel.level = NSStatusWindowLevel;
        panel.opaque = NO;
        panel.backgroundColor = NSColor.clearColor;
        panel.ignoresMouseEvents = YES;
        panel.hidesOnDeactivate = NO;
        panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                                   NSWindowCollectionBehaviorTransient;

        NSVisualEffectView *back = [[NSVisualEffectView alloc] initWithFrame:(NSRect){.size = size}];
        back.material = NSVisualEffectMaterialHUDWindow;
        back.blendingMode = NSVisualEffectBlendingModeBehindWindow;
        back.state = NSVisualEffectStateActive;
        NSImage *corners = [NSImage imageWithSize:NSMakeSize(41, 41) flipped:NO drawingHandler:^BOOL(NSRect r) {
            [[NSBezierPath bezierPathWithRoundedRect:r xRadius:20 yRadius:20] fill];
            return YES;
        }];
        corners.capInsets = NSEdgeInsetsMake(20, 20, 20, 20);
        corners.resizingMode = NSImageResizingModeStretch;
        back.maskImage = corners;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [back addSubview:stack];
        [stack.centerXAnchor constraintEqualToAnchor:back.centerXAnchor].active = YES;
        [stack.centerYAnchor constraintEqualToAnchor:back.centerYAnchor].active = YES;
        panel.contentView = back;

        // Only the newest message stays on the screen.
        __block bool replaced = false;
        NSString *name = @"com.github.t128n.switchblade-theobromine.announce";
        NSString *me = @(getpid()).stringValue;
        NSDistributedNotificationCenter *center = NSDistributedNotificationCenter.defaultCenter;
        [center addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *n) {
            if ([n.object isEqual:me]) return;
            replaced = true;
            wake();
        }];
        [center postNotificationName:name object:me userInfo:nil deliverImmediately:YES];

        panel.alphaValue = 0;
        [panel orderFrontRegardless];
        panel.animator.alphaValue = 1;
        NSAccessibilityPostNotificationWithUserInfo(NSApp, NSAccessibilityAnnouncementRequestedNotification, @{
            NSAccessibilityAnnouncementKey: [NSString stringWithFormat:@"%@. %@", title_text, detail_text],
            NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh),
        });
        run_until([NSDate dateWithTimeIntervalSinceNow:2.2], ^{ return replaced; });
        if (!replaced) {
            panel.animator.alphaValue = 0;
            run_until([NSDate dateWithTimeIntervalSinceNow:0.3], ^{ return replaced; });
        }
        [panel orderOut:nil];
        return THEOBROMINE_TIME_PASSED;
    }
}

@interface TheobromineMenu : NSObject
@property int32_t choice;
@end

@implementation TheobromineMenu
- (void)choose:(NSMenuItem *)item {
    self.choice = (int32_t)item.tag;
    wake();
}
@end

int32_t theobromine_wait(const uint8_t *status, size_t status_len, const uint8_t *badge, size_t badge_len, int32_t screen_on, uint32_t seconds) {
    static NSStatusItem *item;
    static TheobromineMenu *target;
    static id activity;
    @autoreleasepool {
        if (!start_app()) return THEOBROMINE_NO_UI;
        if (!item) {
            target = [TheobromineMenu new];
            // macOS puts a new icon at the far left, where a full menu bar hides it. Start further
            // right, and let macOS remember where the user drags it.
            NSString *position = @"NSStatusItem Preferred Position KeepAwake";
            NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
            if (![defaults objectForKey:position]) [defaults setDouble:300 forKey:position];
            item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
            item.autosaveName = @"KeepAwake";
            item.button.image = cup(screen_on != 0, 14);
            item.button.imagePosition = NSImageLeading;
            item.button.font = [NSFont monospacedDigitSystemFontOfSize:NSFont.systemFontSize weight:NSFontWeightRegular];
            item.menu = [NSMenu new];
            item.menu.autoenablesItems = NO;
            [item.menu addItemWithTitle:@"" action:nil keyEquivalent:@""].enabled = NO;
            [item.menu addItem:NSMenuItem.separatorItem];
            NSMenuItem *screen = [item.menu addItemWithTitle:@"Keep Screen On" action:@selector(choose:) keyEquivalent:@""];
            screen.tag = THEOBROMINE_TOGGLE_SCREEN;
            screen.target = target;
            screen.state = screen_on ? NSControlStateValueOn : NSControlStateValueOff;
            NSMenuItem *off = [item.menu addItemWithTitle:@"Allow Sleep" action:@selector(choose:) keyEquivalent:@""];
            off.tag = THEOBROMINE_ALLOW_SLEEP;
            off.target = target;
            // App Nap would delay the end of a session. This does not itself prevent sleep.
            activity = [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep
                                                                    reason:@"Keep Awake timer"];
            (void)activity;
        }
        NSString *status_text = text(status, status_len);
        [item.menu itemAtIndex:0].title = status_text;
        item.button.title = text(badge, badge_len);
        item.button.toolTip = status_text;

        target.choice = THEOBROMINE_TIME_PASSED;
        run_until([NSDate dateWithTimeIntervalSinceNow:seconds], ^{ return (bool)(target.choice != THEOBROMINE_TIME_PASSED); });
        return target.choice;
    }
}

// Ending the process removes its menu bar icon.
int32_t theobromine_close(void) {
    return 0;
}
