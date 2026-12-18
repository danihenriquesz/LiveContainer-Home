#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
// C entry points keep SwiftUI and the two Objective-C launchers on a single
// implementation in LiveContainerShared. A nil result is a controlled error.
NSDictionary * _Nullable LCPrivacyPrepare(NSString *home, NSString *folder);
NSDictionary * _Nullable LCPrivacyExtension(NSDictionary *snapshot, NSString *parentHome);
BOOL LCPrivacySaveSettings(NSURL *home, NSDictionary *settings);
BOOL LCPrivacyClearManagedGroups(void);
BOOL LCPrivacyClearKeychain(NSURL *home, BOOL retire);
BOOL LCPrivacySaveProfile(NSURL *home, NSDictionary *profile, NSInteger revision);
NS_ASSUME_NONNULL_END
