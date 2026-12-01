#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, VSProfile) {
    VSProfileQHDHiDPI,
    VSProfileUHDHiDPI,
    VSProfileQHD,
    VSProfileUHD,
    VSProfileFHDHiDPI,
    VSProfileHDHiDPI
};

NSString *VSProfileName(VSProfile profile);
NSString *VSProfileToken(VSProfile profile);
BOOL VSProfileFromToken(NSString *token, VSProfile *outProfile);
BOOL VSIsProductionDisplay(CGDirectDisplayID displayID);
NSArray<NSNumber *> *VSOnlineDisplayIDs(void);
BOOL VSReadProfile(CGDirectDisplayID displayID, VSProfile *outProfile);
BOOL VSProfileForMode(CGDisplayModeRef mode, VSProfile *outProfile);
NSString *VSDescribeMode(CGDisplayModeRef mode);
NSString *VSScreenStatus(CGDirectDisplayID displayID);
int VSRunDisplayHost(BOOL testing);
int VSApplyUUSource(NSString *choice);

@interface VirtualScreen : NSObject
@property (nonatomic, readonly) CGDirectDisplayID displayID;
- (instancetype)initForTesting;
- (BOOL)activateProfile:(VSProfile)profile error:(NSError **)error;
- (void)stop;
- (NSString *)statusTextWithProfile:(VSProfile *)outProfile;
@end
