#import <Cocoa/Cocoa.h>

#include "host.h"

#define NAME @"Switchblade Theobromine"

static NSString *text(const uint8_t *bytes, size_t len) {
    return [[NSString alloc] initWithBytes:bytes length:len encoding:NSUTF8StringEncoding] ?: @"";
}

// False over SSH or before login, where AppKit would abort the process.
static bool on_desktop(void) {
    static dispatch_once_t once;
    static bool answer;
    dispatch_once(&once, ^{
        CFDictionaryRef login = CGSessionCopyCurrentDictionary();
        if (!login) return;
        CFRelease(login);
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp finishLaunching];
        answer = true;
    });
    return answer;
}

int32_t theobromine_keep(int32_t mode) {
    static id<NSObject> active;
    id<NSObject> next = nil;
    if (mode != SLEEP_ALLOWED) {
        // This also stops App Nap, which would delay the end of a session.
        NSActivityOptions options = NSActivityUserInitiated;
        if (mode == SCREEN_AWAKE) options |= NSActivityIdleDisplaySleepDisabled;
        next = [NSProcessInfo.processInfo beginActivityWithOptions:options reason:NAME];
        if (!next) return SYSTEM_REFUSED;
    }
    if (active) [NSProcessInfo.processInfo endActivity:active];
    active = next;
    return KEPT;
}

static NSImage *cup(bool filled, CGFloat size) {
    NSImage *image = [NSImage imageWithSystemSymbolName:filled ? @"cup.and.saucer.fill" : @"cup.and.saucer"
                               accessibilityDescription:@"Keep Awake"];
    return [image imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:size weight:NSFontWeightRegular]];
}

static NSTextField *label(NSString *string, NSFont *font, NSColor *color) {
    NSTextField *field = [NSTextField labelWithString:string];
    field.font = font;
    field.textColor = color;
    return field;
}

void theobromine_show(const uint8_t *title, size_t title_len, const uint8_t *detail, size_t detail_len, int32_t mode) {
    @autoreleasepool {
        if (!on_desktop()) return;
        static NSPanel *panel;
        [panel orderOut:nil];

        NSString *title_text = text(title, title_len), *detail_text = text(detail, detail_len);
        NSImageView *icon = [NSImageView imageViewWithImage:cup(mode != SLEEP_ALLOWED, 52)];
        icon.contentTintColor = mode == SLEEP_ALLOWED ? NSColor.secondaryLabelColor : NSColor.systemOrangeColor;
        NSStackView *stack = [NSStackView stackViewWithViews:@[
            icon,
            label(title_text, [NSFont systemFontOfSize:22 weight:NSFontWeightSemibold], NSColor.labelColor),
            label(detail_text, [NSFont systemFontOfSize:14], NSColor.secondaryLabelColor),
        ]];
        stack.orientation = NSUserInterfaceLayoutOrientationVertical;
        stack.spacing = 6;
        [stack setCustomSpacing:12 afterView:icon];
        stack.edgeInsets = NSEdgeInsetsMake(24, 32, 24, 32);

        NSScreen *screen = NSScreen.mainScreen;
        for (NSScreen *s in NSScreen.screens) {
            if (NSMouseInRect(NSEvent.mouseLocation, s.frame, NO)) screen = s;
        }
        NSRect area = screen.visibleFrame;
        NSSize size = {MAX(stack.fittingSize.width, 280), stack.fittingSize.height};
        NSRect frame = {{round(NSMidX(area) - size.width / 2), round(NSMinY(area) + area.size.height * 0.18)}, size};

        panel = [[NSPanel alloc] initWithContentRect:frame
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

        panel.alphaValue = 0;
        [panel orderFrontRegardless];
        panel.animator.alphaValue = 1;
        NSAccessibilityPostNotificationWithUserInfo(NSApp, NSAccessibilityAnnouncementRequestedNotification, @{
            NSAccessibilityAnnouncementKey: [NSString stringWithFormat:@"%@. %@", title_text, detail_text],
            NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh),
        });
        NSPanel *shown = panel;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2200 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            shown.animator.alphaValue = 0;
        });
    }
}

static Event event;

// Ends the wait. Setting `event` alone does not, because AppKit sleeps until something arrives.
static void happened(Event what) {
    event = what;
    if (!on_desktop()) return;
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0 timestamp:0
                                    windowNumber:0 context:nil subtype:0 data1:0 data2:0]
             atStart:NO];
}

@interface TheobromineIcon : NSObject
@property NSStatusItem *item;
@end

@implementation TheobromineIcon
- (void)choose:(NSMenuItem *)choice {
    happened((Event)choice.tag);
}

- (NSMenuItem *)add:(NSString *)title event:(Event)what {
    NSMenuItem *choice = [self.item.menu addItemWithTitle:title action:@selector(choose:) keyEquivalent:@""];
    choice.tag = what;
    choice.target = self;
    return choice;
}

- (void)create {
    // macOS puts a new icon at the far left, where a full menu bar hides it. Start further right,
    // and let macOS remember where the user drags it.
    NSString *position = @"NSStatusItem Preferred Position KeepAwake";
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (![defaults objectForKey:position]) [defaults setDouble:300 forKey:position];
    self.item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    self.item.autosaveName = @"KeepAwake";
    self.item.button.imagePosition = NSImageLeading;
    self.item.button.font = [NSFont monospacedDigitSystemFontOfSize:NSFont.systemFontSize weight:NSFontWeightRegular];
    self.item.menu = [NSMenu new];
    self.item.menu.autoenablesItems = NO;
    [self.item.menu addItemWithTitle:@"" action:nil keyEquivalent:@""].enabled = NO;
    [self.item.menu addItem:NSMenuItem.separatorItem];
    [self add:@"Keep Screen On" event:USER_SWITCHES_SCREEN];
    [self add:@"Allow Sleep" event:USER_ALLOWS_SLEEP];
}

- (void)update:(Mode)mode status:(NSString *)status badge:(NSString *)badge {
    // The process ends moments after sleep is allowed, and its icon with it. Until then it is dimmed.
    self.item.button.appearsDisabled = mode == SLEEP_ALLOWED;
    if (mode == SLEEP_ALLOWED) return;
    if (!self.item) [self create];
    self.item.button.image = cup(mode == SCREEN_AWAKE, 14);
    self.item.button.title = badge;
    self.item.button.toolTip = status;
    [self.item.menu itemAtIndex:0].title = status;
    [self.item.menu itemWithTag:USER_SWITCHES_SCREEN].state = mode == SCREEN_AWAKE ? NSControlStateValueOn : NSControlStateValueOff;
}
@end

int32_t theobromine_wait(int32_t mode, const uint8_t *status, size_t status_len, const uint8_t *badge, size_t badge_len,
                         const uint8_t *folder, size_t folder_len, uint32_t seconds) {
    static TheobromineIcon *icon;
    static dispatch_source_t changes;
    @autoreleasepool {
        if (!changes) {
            icon = [TheobromineIcon new];
            int fd = open(text(folder, folder_len).fileSystemRepresentation, O_EVTONLY | O_CLOEXEC);
            changes = dispatch_source_create(DISPATCH_SOURCE_TYPE_VNODE, (uintptr_t)fd, DISPATCH_VNODE_WRITE, dispatch_get_main_queue());
            dispatch_source_set_event_handler(changes, ^{
                [icon.item.menu cancelTracking]; // an open menu would hold up the answer
                if (event == TIME_PASSED) happened(FOLDER_CHANGED);
            });
            dispatch_resume(changes);
        }
        if (on_desktop()) [icon update:(Mode)mode status:text(status, status_len) badge:text(badge, badge_len)];

        NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
        while (event == TIME_PASSED && end.timeIntervalSinceNow > 0) {
            @autoreleasepool {
                if (!on_desktop()) {
                    CFRunLoopRunInMode(kCFRunLoopDefaultMode, end.timeIntervalSinceNow, true);
                    continue;
                }
                NSEvent *next = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:end inMode:NSDefaultRunLoopMode dequeue:YES];
                if (next) [NSApp sendEvent:next];
            }
        }
        Event what = event;
        event = TIME_PASSED;
        return what;
    }
}
