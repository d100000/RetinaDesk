#import "VirtualScreen.h"
#include <stdio.h>

// CoreGraphics ships these classes without public SDK headers. Resolve classes
// and check selectors at runtime so the menu can report an incompatible OS.
@interface RDDisplayDescriptor : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic) unsigned int vendorID, productID, serialNum, serialNumber;
@property (nonatomic) unsigned int maxPixelsWide, maxPixelsHigh;
@property (nonatomic) CGSize sizeInMillimeters;
@property (nonatomic) CGPoint redPrimary, greenPrimary, bluePrimary, whitePoint;
- (void)setDispatchQueue:(dispatch_queue_t)queue;
@end

@interface RDDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned int)width height:(unsigned int)height
                  refreshRate:(double)refreshRate;
@end

@interface RDDisplaySettings : NSObject
@property (nonatomic) unsigned int hiDPI;
@property (nonatomic, copy) NSArray *modes;
@end

@interface RDDisplay : NSObject
- (instancetype)initWithDescriptor:(RDDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(RDDisplaySettings *)settings;
@property (nonatomic, readonly) CGDirectDisplayID displayID;
@end

typedef struct {
    unsigned int width, height, scale;
    __unsafe_unretained NSString *name, *token;
} ProfileSpec;

static const ProfileSpec profiles[] = {
    [VSProfileQHDHiDPI] = {2560, 1440, 2, @"2K 桌面 · HiDPI", @"qhd-hidpi"},
    [VSProfileUHDHiDPI] = {3840, 2160, 2, @"4K 桌面 · HiDPI", @"uhd-hidpi"},
    [VSProfileQHD] = {2560, 1440, 1, @"2K 桌面 · 标准", @"qhd"},
    [VSProfileUHD] = {3840, 2160, 1, @"4K 桌面 · 标准", @"uhd"},
    [VSProfileFHDHiDPI] = {1920, 1080, 2, @"1080p 桌面 · HiDPI", @"fhd-hidpi"},
    [VSProfileHDHiDPI] = {1280, 720, 2, @"720p 桌面 · HiDPI", @"hd-hidpi"},
};

static const NSInteger profileCount = sizeof(profiles) / sizeof(profiles[0]);
static const unsigned int vendor = 0xF0F0, product = 0x5244, serial = 0x52440001;

NSString *VSProfileName(VSProfile profile) {
    return profile >= 0 && profile < profileCount ? profiles[profile].name : @"未知模式";
}

NSString *VSProfileToken(VSProfile profile) {
    return profile >= 0 && profile < profileCount ? profiles[profile].token : @"";
}

BOOL VSProfileFromToken(NSString *token, VSProfile *outProfile) {
    for (NSInteger i = 0; i < profileCount; ++i) {
        if ([token isEqualToString:profiles[i].token]) {
            if (outProfile) *outProfile = (VSProfile)i;
            return YES;
        }
    }
    return NO;
}

static BOOL hasDisplayIdentity(CGDirectDisplayID displayID, BOOL testing) {
    return displayID && CGDisplayVendorNumber(displayID) == vendor &&
           CGDisplayModelNumber(displayID) == (testing ? product + 1 : product) &&
           CGDisplaySerialNumber(displayID) == (testing ? serial + 1 : serial);
}

BOOL VSIsProductionDisplay(CGDirectDisplayID displayID) {
    return hasDisplayIdentity(displayID, NO);
}

NSArray<NSNumber *> *VSOnlineDisplayIDs(void) {
    uint32_t count = 0;
    if (CGGetOnlineDisplayList(0, NULL, &count) != kCGErrorSuccess) return nil;
    uint32_t capacity = count + 1;
    NSMutableData *buffer = [NSMutableData dataWithLength:capacity * sizeof(CGDirectDisplayID)];
    CGDirectDisplayID *ids = buffer.mutableBytes;
    if (CGGetOnlineDisplayList(capacity, ids, &count) != kCGErrorSuccess) return nil;
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:count];
    for (uint32_t i = 0; i < count; i++) [result addObject:@(ids[i])];
    return result;
}

static BOOL fail(NSError **outError, NSString *description) {
    if (outError) {
        *outError = [NSError errorWithDomain:@"local.retinadesk.display" code:1
                                    userInfo:@{NSLocalizedDescriptionKey: description}];
    }
    return NO;
}

static BOOL supports(Class cls, NSArray<NSString *> *selectors) {
    if (!cls) return NO;
    for (NSString *name in selectors) {
        if (![cls instancesRespondToSelector:NSSelectorFromString(name)]) return NO;
    }
    return YES;
}

static BOOL matches(CGDisplayModeRef mode, ProfileSpec spec) {
    return mode && CGDisplayModeGetWidth(mode) == spec.width &&
           CGDisplayModeGetHeight(mode) == spec.height &&
           CGDisplayModeGetPixelWidth(mode) == spec.width * spec.scale &&
           CGDisplayModeGetPixelHeight(mode) == spec.height * spec.scale;
}

BOOL VSProfileForMode(CGDisplayModeRef mode, VSProfile *outProfile) {
    NSInteger i = 0;
    while (i < profileCount && !matches(mode, profiles[i])) ++i;
    if (i == profileCount) return NO;
    if (outProfile) *outProfile = (VSProfile)i;
    return YES;
}

BOOL VSReadProfile(CGDirectDisplayID displayID, VSProfile *outProfile) {
    if (!displayID || !CGDisplayIsOnline(displayID)) return NO;
    CGDisplayModeRef mode = CGDisplayCopyDisplayMode(displayID);
    BOOL identified = VSProfileForMode(mode, outProfile);
    CGDisplayModeRelease(mode);
    return identified;
}

NSString *VSDescribeMode(CGDisplayModeRef mode) {
    if (!mode) return @"等待读取显示模式";
    return [NSString stringWithFormat:@"桌面 %zu × %zu，渲染 %zu × %zu",
            CGDisplayModeGetWidth(mode), CGDisplayModeGetHeight(mode),
            CGDisplayModeGetPixelWidth(mode), CGDisplayModeGetPixelHeight(mode)];
}

NSString *VSScreenStatus(CGDirectDisplayID displayID) {
    if (!displayID || !CGDisplayIsOnline(displayID)) return @"虚拟显示器离线";
    CGDisplayModeRef mode = CGDisplayCopyDisplayMode(displayID);
    NSString *text = VSDescribeMode(mode);
    CGDisplayModeRelease(mode);
    return text;
}

static CGDisplayModeRef copyMatchingMode(CGDirectDisplayID displayID, ProfileSpec spec) {
    NSDictionary *options = @{(__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES};
    NSArray *modes = CFBridgingRelease(CGDisplayCopyAllDisplayModes(displayID, (__bridge CFDictionaryRef)options));
    for (id value in modes) {
        CGDisplayModeRef mode = (__bridge CGDisplayModeRef)value;
        if (matches(mode, spec)) return CGDisplayModeRetain(mode);
    }
    return NULL;
}

static CGError setMode(CGDirectDisplayID target, CGDisplayModeRef mode, CGConfigureOption scope) {
    if (scope == kCGConfigureForAppOnly) return CGDisplaySetDisplayMode(target, mode, NULL);
    // A short-lived command must leave the selected mode active after it exits.
    CGDisplayConfigRef config = NULL;
    CGError result = CGBeginDisplayConfiguration(&config);
    if (result != kCGErrorSuccess) return result;
    result = CGConfigureDisplayWithDisplayMode(config, target, mode, NULL);
    if (result != kCGErrorSuccess) {
        CGCancelDisplayConfiguration(config);
        return result;
    }
    return CGCompleteDisplayConfiguration(config, scope);
}

static BOOL applyVerifiedMode(CGDirectDisplayID target, VSProfile profile, BOOL testing,
                              BOOL restoreOnFailure, CGConfigureOption scope,
                              NSString **confirmedStatus, NSError **error) {
    CGDisplayModeRef previous = restoreOnFailure ? CGDisplayCopyDisplayMode(target) : NULL;
    ProfileSpec spec = profiles[profile];
    BOOL verified = NO, requested = NO;
    CGError lastError = kCGErrorSuccess;
    NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 5.0;
    for (;;) {
        BOOL online = [VSOnlineDisplayIDs() containsObject:@(target)] && hasDisplayIdentity(target, testing);
        CGDisplayModeRef active = online ? CGDisplayCopyDisplayMode(target) : NULL;
        verified = online && CGDisplayIsActive(target) && matches(active, spec);
        if (verified && confirmedStatus) *confirmedStatus = VSDescribeMode(active);
        CGDisplayModeRelease(active);
        if (verified || NSProcessInfo.processInfo.systemUptime >= deadline) break;
        if (online && !requested) {
            CGDisplayModeRef desired = copyMatchingMode(target, spec);
            if (desired) {
                lastError = setMode(target, desired, scope);
                requested = (lastError == kCGErrorSuccess);
                CGDisplayModeRelease(desired);
                // Allow time to read back the mode after a blocking framebuffer reallocation.
                if (requested) deadline = NSProcessInfo.processInfo.systemUptime + 5.0;
            }
        }
        [NSThread sleepForTimeInterval:0.075];
    }
    if (!verified) {
        NSString *detail = VSScreenStatus(target);
        if (requested && previous && hasDisplayIdentity(target, testing) &&
            [VSOnlineDisplayIDs() containsObject:@(target)]) setMode(target, previous, scope);
        NSString *code = lastError == kCGErrorSuccess ? @"" :
                         [NSString stringWithFormat:@"（CoreGraphics %d）", (int)lastError];
        fail(error, [NSString stringWithFormat:@"未能启用%@%@。系统回报：%@。", VSProfileName(profile), code, detail]);
    }
    CGDisplayModeRelease(previous);
    return verified;
}

int VSApplyUUSource(NSString *choice) {
    VSProfile profile;
    if ([choice isEqualToString:@"2k"]) profile = VSProfileHDHiDPI;
    else if ([choice isEqualToString:@"4k"]) profile = VSProfileFHDHiDPI;
    else {
        fprintf(stderr, "请选择 2k 或 4k 作为 UU 画面来源的渲染分辨率。\n");
        return 2;
    }
    CGDirectDisplayID target = kCGNullDirectDisplay;
    for (NSNumber *number in VSOnlineDisplayIDs()) {
        CGDirectDisplayID candidate = number.unsignedIntValue;
        if (!VSIsProductionDisplay(candidate)) continue;
        if (target) {
            fprintf(stderr, "发现多台 RetinaDesk 显示器。请退出多余的 RetinaDesk 实例后重试。\n");
            return 1;
        }
        target = candidate;
    }
    if (!target) {
        fprintf(stderr, "没有找到已启用的 RetinaDesk 显示器。请在 Mac mini 的已登录桌面打开 RetinaDesk 并启用一个模式，再重试。\n");
        return 1;
    }
    NSError *error = nil;
    NSString *status = nil;
    if (!applyVerifiedMode(target, profile, NO, YES, kCGConfigureForSession, &status, &error)) {
        fprintf(stderr, "%s 请确认 RetinaDesk 仍处于启用状态后重试。\n", error.localizedDescription.UTF8String);
        return 1;
    }
    CFStringRef appID = CFSTR("local.retinadesk.app");
    NSDictionary *preferences = @{@"Enabled": @YES, @"Profile": VSProfileToken(profile)};
    CFPreferencesSetMultiple((__bridge CFDictionaryRef)preferences, NULL, appID,
                             kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (!CFPreferencesSynchronize(appID, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) {
        fprintf(stderr, "RetinaDesk 已切换至%s，但无法保存登录后的模式。请重新运行以保存选择。\n", status.UTF8String);
        return 1;
    }
    printf("RetinaDesk（显示器 ID %u）：%s，2× HiDPI。\n", target, status.UTF8String);
    return 0;
}

@interface RDDisplaySession : NSObject
@property (nonatomic, readonly) CGDirectDisplayID displayID;
- (instancetype)initForTesting;
- (BOOL)activateProfile:(VSProfile)profile error:(NSError **)error;
- (void)stop;
@end

@implementation RDDisplaySession {
    RDDisplay *_display;
    BOOL _testing;
}

- (instancetype)initForTesting {
    if ((self = [super init])) _testing = YES;
    return self;
}

- (CGDirectDisplayID)displayID {
    return _display.displayID;
}

- (BOOL)createDisplay:(NSError **)error {
    Class descriptorClass = NSClassFromString(@"CGVirtualDisplayDescriptor");
    Class displayClass = NSClassFromString(@"CGVirtualDisplay");
    Class settingsClass = NSClassFromString(@"CGVirtualDisplaySettings");
    Class modeClass = NSClassFromString(@"CGVirtualDisplayMode");
    if (!supports(descriptorClass, @[@"setName:", @"setVendorID:", @"setProductID:", @"setSerialNum:",
                                     @"setMaxPixelsWide:", @"setMaxPixelsHigh:", @"setSizeInMillimeters:",
                                     @"setDispatchQueue:"]) ||
        !supports(displayClass, @[@"initWithDescriptor:", @"applySettings:", @"displayID"]) ||
        !supports(settingsClass, @[@"setHiDPI:", @"setModes:"]) ||
        !supports(modeClass, @[@"initWithWidth:height:refreshRate:"])) {
        return fail(error, @"此版本 macOS 的 CoreGraphics 未提供所需的虚拟显示接口。");
    }

    RDDisplayDescriptor *descriptor = [[descriptorClass alloc] init];
    descriptor.name = _testing ? @"RetinaDesk Test" : @"RetinaDesk";
    descriptor.vendorID = vendor;
    descriptor.productID = _testing ? product + 1 : product;
    descriptor.serialNum = _testing ? serial + 1 : serial;
    if ([descriptor respondsToSelector:@selector(setSerialNumber:)]) {
        descriptor.serialNumber = descriptor.serialNum;
    }
    descriptor.maxPixelsWide = 7680;
    descriptor.maxPixelsHigh = 4320;
    descriptor.sizeInMillimeters = CGSizeMake(700, 393.75);
    [descriptor setDispatchQueue:dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0)];
    if (supports(descriptorClass, @[@"setRedPrimary:", @"setGreenPrimary:", @"setBluePrimary:", @"setWhitePoint:"])) {
        descriptor.redPrimary = CGPointMake(0.640, 0.330);
        descriptor.greenPrimary = CGPointMake(0.300, 0.600);
        descriptor.bluePrimary = CGPointMake(0.150, 0.060);
        descriptor.whitePoint = CGPointMake(0.3127, 0.3290);
    }

    RDDisplay *display = [[displayClass alloc] initWithDescriptor:descriptor];
    if (!display) return fail(error, @"WindowServer 未能创建虚拟显示器。请在已登录的图形桌面中运行 RetinaDesk。");

    // Advertise all sizes once. Switching profiles then preserves the display ID,
    // including for clients that remember which screen they are sharing.
    const unsigned int widths[] = {2560, 3840, 1920, 1280, 5120, 7680};
    NSMutableArray *modes = [NSMutableArray array];
    for (size_t i = 0; i < sizeof(widths) / sizeof(widths[0]); ++i) {
        RDDisplayMode *mode = [[modeClass alloc] initWithWidth:widths[i]
                                                       height:widths[i] * 9 / 16 refreshRate:60.0];
        if (!mode) return fail(error, @"CoreGraphics 无法构建虚拟显示模式。");
        [modes addObject:mode];
    }
    RDDisplaySettings *settings = [[settingsClass alloc] init];
    settings.hiDPI = 1;
    settings.modes = modes;
    if (![display applySettings:settings]) return fail(error, @"WindowServer 拒绝了虚拟显示器的分辨率设置。");
    _display = display;
    return YES;
}

- (BOOL)activateProfile:(VSProfile)profile error:(NSError **)error {
    if (profile < 0 || profile >= profileCount) return fail(error, @"无法识别此显示模式。");
    if (_display && ![VSOnlineDisplayIDs() containsObject:@(_display.displayID)]) [self stop];
    BOOL created = !_display;
    if (created) {
        NSError *creationError = nil;
        BOOL ready;
        @autoreleasepool {
            ready = [self createDisplay:&creationError];
        }
        if (!ready) {
            if (error) *error = creationError;
            return NO;
        }
    }

    BOOL verified = applyVerifiedMode(_display.displayID, profile, _testing, !created,
                                      kCGConfigureForAppOnly, NULL, error);
    if (!verified && created && !_testing) [self stop];
    return verified;
}

- (void)stop {
    _display = nil;
}

@end

int VSRunDisplayHost(BOOL testing) {
    // WindowServer can retain a display that changed modes until its owning
    // process exits. EOF ends this helper even if the menu app is force-quit.
    RDDisplaySession *session = testing ? [[RDDisplaySession alloc] initForTesting] : [RDDisplaySession new];
    char buffer[128];
    while (fgets(buffer, sizeof(buffer), stdin)) {
        @autoreleasepool {
            NSString *command = [[NSString stringWithUTF8String:buffer]
                    stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet];
            VSProfile profile;
            NSError *error = nil;
            BOOL ok = VSProfileFromToken(command, &profile) && [session activateProfile:profile error:&error];
            VSProfile active;
            NSString *token = VSReadProfile(session.displayID, &active) ? VSProfileToken(active) : @"";
            NSDictionary *reply = @{@"ok": @(ok), @"id": @(session.displayID),
                                    @"status": VSScreenStatus(session.displayID), @"profile": token,
                                    @"error": ok ? @"" : (error.localizedDescription ?: @"无法识别此显示模式。")};
            NSData *json = [NSJSONSerialization dataWithJSONObject:reply options:0 error:NULL];
            if (!json || fwrite(json.bytes, 1, json.length, stdout) != json.length ||
                fputc('\n', stdout) == EOF || fflush(stdout) != 0) return 1;
            if (!ok && !session.displayID) break;
        }
    }
    [session stop];
    return 0;
}
