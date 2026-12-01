#import <AppKit/AppKit.h>
#import "VirtualScreen.h"
#include <string.h>

static NSString *const enabledKey = @"Enabled";
static NSString *const profileKey = @"Profile";
static const VSProfile defaultProfile = VSProfileFHDHiDPI;

@interface AppDelegate : NSObject <NSApplicationDelegate, NSMenuDelegate>
@property(nonatomic, strong) VirtualScreen *screen;
@property(nonatomic, strong) NSStatusItem *statusItem;
@property(nonatomic, strong) NSMenu *menu;
@property(nonatomic, strong) NSMenuItem *statusLine;
@property(nonatomic, strong) NSMenuItem *errorItem;
@property(nonatomic, strong) NSMenuItem *retryItem;
@property(nonatomic, strong) NSMenuItem *offItem;
@property(nonatomic, strong) NSMutableArray<NSMenuItem *> *modeItems;
@property(nonatomic, strong) NSTimer *recoveryTimer;
@property(nonatomic, copy) NSString *lastError;
@property(nonatomic) VSProfile savedProfile;
@property(nonatomic) VSProfile failedProfile;
@property(nonatomic) BOOL enabled;
@property(nonatomic) BOOL asleep;
@property(nonatomic) NSUInteger failureCount;
@end

@implementation AppDelegate

- (VSProfile)preferredProfile {
    VSProfile profile = defaultProfile;
    VSProfileFromToken([NSUserDefaults.standardUserDefaults stringForKey:profileKey], &profile);
    return profile;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults registerDefaults:@{enabledKey: @YES, profileKey: VSProfileToken(defaultProfile)}];
    self.savedProfile = [self preferredProfile];
    self.enabled = [defaults boolForKey:enabledKey];
    self.screen = [VirtualScreen new];
    [self buildMenu];
    NSNotificationCenter *workspace = NSWorkspace.sharedWorkspace.notificationCenter;
    [workspace addObserver:self selector:@selector(systemWillSleep:) name:NSWorkspaceWillSleepNotification object:nil];
    [workspace addObserver:self selector:@selector(systemWoke:) name:NSWorkspaceDidWakeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(screensChanged:)
                                              name:NSApplicationDidChangeScreenParametersNotification object:nil];
    if (self.enabled) {
        [self activate:self.savedProfile remember:NO];
    } else {
        [self refreshMenu];
    }
}

- (NSMenuItem *)addAction:(NSString *)title selector:(SEL)selector key:(NSString *)key {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:selector keyEquivalent:key];
    item.target = self;
    [self.menu addItem:item];
    return item;
}

- (void)addSection:(NSString *)title {
    if (@available(macOS 14.0, *)) {
        [self.menu addItem:[NSMenuItem sectionHeaderWithTitle:title]];
    } else {
        NSMenuItem *header = [[NSMenuItem alloc] initWithTitle:title action:nil keyEquivalent:@""];
        header.enabled = NO;
        [self.menu addItem:header];
    }
}

- (void)addMode:(VSProfile)profile title:(NSString *)title {
    NSMenuItem *item = [self addAction:title selector:@selector(selectMode:) key:@""];
    item.tag = profile;
    [self.modeItems addObject:item];
}

- (void)buildMenu {
    self.modeItems = [NSMutableArray array];
    self.menu = [[NSMenu alloc] initWithTitle:@"RetinaDesk"];
    self.menu.autoenablesItems = NO;
    self.menu.delegate = self;
    self.statusLine = [self addAction:@"RetinaDesk" selector:NULL key:@""];
    self.statusLine.enabled = NO;
    self.errorItem = [self addAction:@"查看显示器错误…" selector:@selector(showError:) key:@""];
    self.retryItem = [self addAction:@"重试" selector:@selector(retryMode:) key:@""];
    [self.menu addItem:NSMenuItem.separatorItem];
    [self addSection:@"UU 远程画面源 · Mac HiDPI"];
    [self addMode:VSProfileHDHiDPI title:@"2K　2560 × 1440 像素（桌面 1280 × 720）"];
    [self addMode:VSProfileFHDHiDPI title:@"4K　3840 × 2160 像素（桌面 1920 × 1080）"];
    [self addAction:@"如何在另一台 Mac 上设置 UU 画质…" selector:@selector(showUUHelp:) key:@""];
    [self.menu addItem:NSMenuItem.separatorItem];
    [self addSection:@"大桌面 HiDPI · 桌面尺寸 → 渲染像素"];
    [self addMode:VSProfileQHDHiDPI title:@"2560 × 1440   →   5120 × 2880"];
    [self addMode:VSProfileUHDHiDPI title:@"3840 × 2160   →   7680 × 4320"];
    [self.menu addItem:NSMenuItem.separatorItem];
    [self addSection:@"标准分辨率 · 1×"];
    [self addMode:VSProfileQHD title:@"2K　2560 × 1440"];
    [self addMode:VSProfileUHD title:@"4K　3840 × 2160"];
    [self.menu addItem:NSMenuItem.separatorItem];
    self.offItem = [self addAction:@"停用虚拟显示器" selector:@selector(disableDisplay:) key:@""];
    [self addAction:@"退出 RetinaDesk" selector:@selector(quit:) key:@"q"];
    self.statusItem = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    NSStatusBarButton *button = self.statusItem.button;
    NSImage *icon = [NSImage imageWithSystemSymbolName:@"display" accessibilityDescription:@"RetinaDesk 虚拟显示器"];
    if (icon) {
        button.image = icon;
    } else {
        button.title = @"RetinaDesk";
    }
    self.statusItem.menu = self.menu;
}

- (BOOL)isOnline {
    CGDirectDisplayID display = self.screen.displayID;
    return display != kCGNullDirectDisplay && [VSOnlineDisplayIDs() containsObject:@(display)];
}

- (void)refreshMenu {
    BOOL online = [self isOnline];
    NSString *text = self.enabled ? @"虚拟显示器离线" : @"虚拟显示器已停用";
    VSProfile currentProfile = (VSProfile)-1;
    if (online) text = [self.screen statusTextWithProfile:&currentProfile];
    self.statusLine.title = text;
    self.statusItem.button.toolTip = [@"RetinaDesk · " stringByAppendingString:text];
    self.errorItem.hidden = !self.lastError;
    self.retryItem.hidden = !self.lastError;
    self.offItem.enabled = self.enabled || online;
    for (NSMenuItem *item in self.modeItems) {
        item.state = online && item.tag == currentProfile ? NSControlStateValueOn : NSControlStateValueOff;
    }
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
    [self refreshMenu];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)visible {
    [self.statusItem.button performClick:nil];
    return NO;
}

- (void)cancelRecovery {
    [self.recoveryTimer invalidate];
    self.recoveryTimer = nil;
}

- (void)scheduleRecoveryAfter:(NSTimeInterval)delay {
    if (!self.enabled || self.asleep || self.recoveryTimer || [self isOnline]) return;
    self.recoveryTimer = [NSTimer scheduledTimerWithTimeInterval:delay target:self
                                                       selector:@selector(recover:) userInfo:nil repeats:NO];
}

- (void)recover:(NSTimer *)timer {
    self.recoveryTimer = nil;
    if (self.enabled && !self.asleep && ![self isOnline]) {
        self.savedProfile = [self preferredProfile];
        [self activate:self.savedProfile remember:NO];
    }
}

- (void)activate:(VSProfile)profile remember:(BOOL)remember {
    [self cancelRecovery];
    NSError *error = nil;
    if ([self.screen activateProfile:profile error:&error]) {
        self.lastError = nil;
        self.failureCount = 0;
        if (remember) {
            self.savedProfile = profile;
            self.enabled = YES;
            NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
            [defaults setObject:VSProfileToken(profile) forKey:profileKey];
            [defaults setBool:YES forKey:enabledKey];
        }
    } else {
        self.failedProfile = profile;
        self.lastError = error.localizedDescription ?: @"系统未能创建虚拟显示器。";
        NSLog(@"RetinaDesk %@: %@", VSProfileToken(profile), self.lastError);
        // On a failed switch, recover the last working mode if it went offline.
        static const NSTimeInterval delays[] = {2, 5, 10, 20, 40, 60};
        if (self.failureCount < sizeof(delays) / sizeof(delays[0])) {
            [self scheduleRecoveryAfter:delays[self.failureCount]];
            self.failureCount++;
        }
    }
    [self refreshMenu];
}

- (void)selectMode:(NSMenuItem *)sender {
    self.failureCount = 0;
    [self activate:(VSProfile)sender.tag remember:YES];
    if (self.lastError) [self showError:nil];
}

- (void)retryMode:(id)sender {
    self.failureCount = 0;
    [self activate:self.failedProfile remember:YES];
    if (self.lastError) [self showError:nil];
}

- (void)showError:(id)sender {
    if (!self.lastError) return;
    NSAlert *alert = [NSAlert new];
    alert.messageText = [NSString stringWithFormat:@"无法启用%@", VSProfileName(self.failedProfile)];
    alert.informativeText = self.lastError;
    [alert addButtonWithTitle:@"好"];
    [NSApp activateIgnoringOtherApps:YES];
    [alert runModal];
}

- (void)showUUHelp:(id)sender {
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"在控制端 Mac 上设置 UU 画质";
    alert.informativeText = @"打开 UU 远程窗口右上角的「控制中心」。\n\n"
        @"如果有多个显示屏，选择 RetinaDesk。将「分辨率」设为「跟随被控端」。\n\n"
        @"2K 画面源对应「画质 → 超清」，4K 画面源对应「画质 → 蓝光」。可选档位以控制端实际显示为准。";
    [alert addButtonWithTitle:@"好"];
    [NSApp activateIgnoringOtherApps:YES];
    [alert runModal];
}

- (void)disableDisplay:(id)sender {
    [self cancelRecovery];
    self.enabled = NO;
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:enabledKey];
    [self.screen stop];
    self.lastError = nil;
    self.failureCount = 0;
    [self refreshMenu];
}

- (void)systemWillSleep:(NSNotification *)notification {
    self.asleep = YES;
    [self cancelRecovery];
}

- (void)systemWoke:(NSNotification *)notification {
    self.asleep = NO;
    self.failureCount = 0;
    [self scheduleRecoveryAfter:2];
}

- (void)screensChanged:(NSNotification *)notification {
    if (self.failureCount == 0) [self scheduleRecoveryAfter:2];
}

- (void)quit:(id)sender {
    [NSApp terminate:nil];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [self cancelRecovery];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:self];
    [self.screen stop];
}
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc == 2 && strcmp(argv[1], "--display-host") == 0) return VSRunDisplayHost(NO);
        if (argc == 2 && strcmp(argv[1], "--test-display-host") == 0) return VSRunDisplayHost(YES);
        if (argc >= 2 && strcmp(argv[1], "--uu-source") == 0) {
            return VSApplyUUSource(argc == 3 ? [NSString stringWithUTF8String:argv[2]] : nil);
        }
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        __attribute__((objc_precise_lifetime)) AppDelegate *delegate = [AppDelegate new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
