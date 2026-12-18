#pragma once
#import <Foundation/Foundation.h>
#import "LCPrivacyPolicy.h"

// All callers are host code before the guest security hooks are installed.
NSString *LCGroupName(NSInteger group);
BOOL LCVerifyOwner(NSInteger group, NSString *containerID);
BOOL LCResetOwnedGroup(NSInteger group, NSString *containerID, BOOL retire);
NSInteger LCReserveGroup(NSString *owner, const bool reserved[LCGroupCount]);
