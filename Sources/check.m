#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>
#import "VirtualScreen.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    VSProfile profile;
    size_t width, height;
    size_t pixelWidth, pixelHeight;
} ExpectedMode;

// These values are independent of the display implementation so the check
// can catch accidental swaps between desktop points and backing pixels.
static const ExpectedMode profiles[] = {
    {VSProfileQHDHiDPI, 2560, 1440, 5120, 2880},
    {VSProfileUHDHiDPI, 3840, 2160, 7680, 4320},
    {VSProfileQHD,      2560, 1440, 2560, 1440},
    {VSProfileUHD,      3840, 2160, 3840, 2160},
    {VSProfileFHDHiDPI, 1920, 1080, 3840, 2160},
    {VSProfileHDHiDPI,  1280,  720, 2560, 1440},
};
static const size_t profileCount = sizeof(profiles) / sizeof(profiles[0]);

static BOOL ModeMatches(CGDisplayModeRef mode, ExpectedMode expected) {
    return mode && CGDisplayModeGetWidth(mode) == expected.width &&
           CGDisplayModeGetHeight(mode) == expected.height &&
           CGDisplayModeGetPixelWidth(mode) == expected.pixelWidth &&
           CGDisplayModeGetPixelHeight(mode) == expected.pixelHeight;
}

static void PrintMode(FILE *stream, CGDisplayModeRef mode) {
    if (!mode) {
        fprintf(stream, "系统尚未提供显示模式");
        return;
    }
    fprintf(stream, "桌面 %zu × %zu 点，渲染 %zu × %zu 像素",
            CGDisplayModeGetWidth(mode), CGDisplayModeGetHeight(mode),
            CGDisplayModeGetPixelWidth(mode), CGDisplayModeGetPixelHeight(mode));
    double hz = CGDisplayModeGetRefreshRate(mode);
    if (hz > 0) fprintf(stream, "，%.2f Hz", hz);
}

static void PrintAvailableModes(CGDirectDisplayID displayID) {
    if (!displayID) return;
    CGDisplayModeRef current = CGDisplayCopyDisplayMode(displayID);
    fprintf(stderr, "当前模式：");
    PrintMode(stderr, current);
    fprintf(stderr, "\n");
    if (current) CFRelease(current);

    NSDictionary *options = @{(__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES};
    CFArrayRef modes = CGDisplayCopyAllDisplayModes(displayID, (__bridge CFDictionaryRef)options);
    CFIndex count = modes ? CFArrayGetCount(modes) : 0;
    fprintf(stderr, "系统报告的可用模式（%ld 个）：\n", (long)count);
    for (CFIndex i = 0; i < count; i++) {
        CGDisplayModeRef mode = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, i);
        fprintf(stderr, "  ");
        PrintMode(stderr, mode);
        fprintf(stderr, "\n");
    }
    if (modes) CFRelease(modes);
}

static int InspectOnlineDisplays(BOOL requireProduction, const VSProfile *expected) {
    NSArray<NSNumber *> *screens = VSOnlineDisplayIDs();
    if (!screens) {
        fprintf(stderr, "读取在线显示器列表失败。\n");
        return 1;
    }
    printf("当前图形会话有 %lu 台在线显示器。\n", (unsigned long)screens.count);
    NSUInteger productionCount = 0;
    BOOL healthyProduction = NO;
    for (NSNumber *number in screens) {
        CGDirectDisplayID displayID = number.unsignedIntValue;
        BOOL production = VSIsProductionDisplay(displayID);
        BOOL active = CGDisplayIsActive(displayID);
        CGDisplayModeRef current = CGDisplayCopyDisplayMode(displayID);
        printf("%s显示器 ID %u%s%s，vendor 0x%x，product 0x%x，serial 0x%x\n  ",
               production ? "RetinaDesk " : "", displayID,
               CGDisplayIsMain(displayID) ? "（主屏）" : "",
               active ? "（活动）" : "（未激活）",
               CGDisplayVendorNumber(displayID), CGDisplayModelNumber(displayID),
               CGDisplaySerialNumber(displayID));
        PrintMode(stdout, current);
        printf("\n");
        if (production) {
            productionCount++;
            BOOL matched = NO, selected = NO;
            for (size_t j = 0; j < profileCount; j++) {
                if (ModeMatches(current, profiles[j])) {
                    matched = YES;
                    selected = !expected || profiles[j].profile == *expected;
                    printf("  %s\n", VSProfileName(profiles[j].profile).UTF8String);
                    break;
                }
            }
            healthyProduction |= active && CGDisplayIsOnline(displayID) && selected;
            if (requireProduction && !matched) PrintAvailableModes(displayID);
        }
        if (current) CFRelease(current);
    }
    if (expected && productionCount > 1) {
        fprintf(stderr, "检测到多台 RetinaDesk 显示器，无法确认唯一的 UU 画面源。\n");
        return 1;
    }
    if (requireProduction && !healthyProduction) {
        if (expected && productionCount) {
            fprintf(stderr, "当前 RetinaDesk 活动画面源未匹配指定档位：%s。\n", VSProfileName(*expected).UTF8String);
            return 1;
        }
        fprintf(stderr, "%s\n", productionCount
                ? "RetinaDesk 显示器尚未激活，或当前尺寸不符合任何预设。"
                : "当前图形会话未找到 RetinaDesk 显示器。请在 Mac mini 登录后开启虚拟屏。");
        return 1;
    }
    return 0;
}

static void AllowDisplayUpdate(void) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.10]];
}

static int CheckTestMode(const char *idText, const char *token) {
    char *end = NULL;
    unsigned long long parsed = strtoull(idText, &end, 10);
    if (idText[0] < '0' || idText[0] > '9' || *end || !parsed || parsed > UINT32_MAX) {
        fprintf(stderr, "无效的测试显示器 ID：%s\n", idText);
        return 2;
    }
    const ExpectedMode *expected = NULL;
    for (size_t j = 0; j < profileCount; j++) {
        if (strcmp(token, VSProfileToken(profiles[j].profile).UTF8String) == 0) {
            expected = &profiles[j];
            break;
        }
    }
    if (!expected) {
        fprintf(stderr, "无效的测试模式：%s\n", token);
        return 2;
    }
    CGDirectDisplayID displayID = (CGDirectDisplayID)parsed;
    NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 5.0;
    do {
        CGDisplayModeRef mode = CGDisplayCopyDisplayMode(displayID);
        BOOL ready = [VSOnlineDisplayIDs() containsObject:@(displayID)] && CGDisplayIsActive(displayID) &&
                     CGDisplayVendorNumber(displayID) == 0xf0f0 && CGDisplayModelNumber(displayID) == 0x5245 &&
                     CGDisplaySerialNumber(displayID) == 0x52440002 && ModeMatches(mode, *expected);
        if (mode) CFRelease(mode);
        if (ready) return 0;
        AllowDisplayUpdate();
    } while (NSProcessInfo.processInfo.systemUptime < deadline);
    fprintf(stderr, "独立进程未能验证测试屏 ID %u 的 %s 模式（vendor 0x%x，product 0x%x，serial 0x%x）。\n",
            displayID, token, CGDisplayVendorNumber(displayID), CGDisplayModelNumber(displayID),
            CGDisplaySerialNumber(displayID));
    PrintAvailableModes(displayID);
    return 1;
}

static BOOL CheckInFreshProcess(CGDirectDisplayID displayID, ExpectedMode expected) {
    // A long-lived CoreGraphics client may cache mode data across display
    // destruction and recreation. Each observer starts with a fresh connection.
    NSTask *reader = [[NSTask alloc] init];
    reader.executableURL = NSBundle.mainBundle.executableURL;
    reader.arguments = @[@"--check-test-mode", @(displayID).stringValue, VSProfileToken(expected.profile)];
    NSError *error = nil;
    if (![reader launchAndReturnError:&error]) {
        fprintf(stderr, "无法启动独立验证进程：%s\n", error.localizedDescription.UTF8String);
        return NO;
    }
    [reader waitUntilExit];
    return reader.terminationReason == NSTaskTerminationReasonExit && reader.terminationStatus == 0;
}

static BOOL ActivateAndCheck(VirtualScreen *screen, ExpectedMode expected, CGDirectDisplayID *originalID) {
    const char *name = VSProfileName(expected.profile).UTF8String;
    NSError *error = nil;
    if (![screen activateProfile:expected.profile error:&error]) {
        fprintf(stderr, "启用 %s 失败：%s\n", name,
                error.localizedDescription.UTF8String ?: "没有错误详情。请确认可访问图形会话。");
        PrintAvailableModes(screen.displayID);
        return NO;
    }
    CGDirectDisplayID displayID = screen.displayID;
    if (!*originalID) *originalID = displayID;
    if (!displayID || displayID != *originalID) {
        fprintf(stderr, "测试屏标识异常：初始 ID %u，当前 ID %u。\n", *originalID, displayID);
        return NO;
    }
    if (!CheckInFreshProcess(displayID, expected)) {
        fprintf(stderr, "%s 未达到预期：桌面 %zu × %zu 点，渲染 %zu × %zu 像素。\n",
                name, expected.width, expected.height, expected.pixelWidth, expected.pixelHeight);
        return NO;
    }
    printf("通过 %s（屏幕 ID %u）：%zu × %zu 点，%zu × %zu 像素\n",
           name, displayID, expected.width, expected.height, expected.pixelWidth, expected.pixelHeight);
    fflush(stdout);
    return YES;
}

static BOOL StopAndCheck(VirtualScreen *screen, CGDirectDisplayID originalID) {
    CGDirectDisplayID lastID = screen.displayID;
    [screen stop];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5.0];
    // On a headless Mac the OS publishes a fallback display after removing the
    // last virtual screen. IsOnline(oldID) may still return true for a retired
    // ID. Verify disappearance from the actual enumerated display list.
    do {
        NSArray *online = VSOnlineDisplayIDs();
        if (online && ![online containsObject:@(originalID)] && ![online containsObject:@(lastID)]) return YES;
        AllowDisplayUpdate();
    } while (deadline.timeIntervalSinceNow > 0);
    InspectOnlineDisplays(NO, NULL);
    fprintf(stderr, "停用后未能确认测试屏已从在线显示器列表消失。\n");
    return NO;
}

static int RunSelfTest(void) {
    VirtualScreen *screen = [[VirtualScreen alloc] initForTesting];
    if (!screen) {
        fprintf(stderr, "无法初始化测试显示器。请在已登录用户的图形会话中运行。\n");
        return 1;
    }
    CGDirectDisplayID originalID = 0;
    BOOL verified = YES;
    for (size_t step = 0; step < 2 * profileCount - 1; step++) {
        @autoreleasepool {
            size_t index = step < profileCount ? step : 2 * profileCount - 2 - step;
            verified = ActivateAndCheck(screen, profiles[index], &originalID);
        }
        if (!verified) break;
    }
    if (!StopAndCheck(screen, originalID) || !verified) return 1;

    printf("测试屏已离线，重新启用第一个预设。\n");
    CGDirectDisplayID restartedID = 0;
    @autoreleasepool {
        verified = ActivateAndCheck(screen, profiles[0], &restartedID);
    }
    if (!StopAndCheck(screen, restartedID) || !verified) return 1;
    printf("已验证六种预设的往返切换、停用后重新创建及两次移除。\n");
    return 0;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc == 4 && strcmp(argv[1], "--check-test-mode") == 0) return CheckTestMode(argv[2], argv[3]);
        if (argc == 3 && strcmp(argv[1], "--status") == 0) {
            VSProfile expected;
            if (strcmp(argv[2], "2k") == 0) expected = VSProfileHDHiDPI;
            else if (strcmp(argv[2], "4k") == 0) expected = VSProfileFHDHiDPI;
            else {
                fprintf(stderr, "用法：%s --status [2k | 4k]\n", argv[0]);
                return 2;
            }
            return InspectOnlineDisplays(YES, &expected);
        }
        if (argc == 1) return InspectOnlineDisplays(NO, NULL);
        if (argc == 2) {
            if (strcmp(argv[1], "--display-host") == 0) return VSRunDisplayHost(NO);
            if (strcmp(argv[1], "--test-display-host") == 0) return VSRunDisplayHost(YES);
            if (strcmp(argv[1], "--status") == 0) return InspectOnlineDisplays(YES, NULL);
            if (strcmp(argv[1], "--self-test") == 0) return RunSelfTest();
        }
        fprintf(stderr, "用法：%s [--status [2k | 4k] | --self-test]\n", argv[0]);
        return 2;
    }
}
