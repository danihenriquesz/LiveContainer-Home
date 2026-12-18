#pragma once
#import <Foundation/Foundation.h>
#import "LCDeviceProfileManager.h"
#import "LCFileIsolation.h"
#import "LCHookEngine.h"
NSString *LCPrivacyStart(NSDictionary *snapshot, BOOL extension);
NSDictionary *LCPrivacySnapshot(void);
NSString *LCGuestGroupRoot(void);
