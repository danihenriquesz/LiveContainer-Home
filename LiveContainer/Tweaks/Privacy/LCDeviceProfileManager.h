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
// Host-side editor API. Reading a launched profile does not mark the UI
// process as a guest. Changes take effect on the next launch.
NSDictionary * _Nullable LCPrivacyProfileForContainer(NSURL *home);
BOOL LCPrivacySaveProfile(NSURL *home, NSDictionary *profile, NSInteger revision);
NS_ASSUME_NONNULL_END
