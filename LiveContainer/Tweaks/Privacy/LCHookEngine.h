#pragma once
#import "LCPrivacyModule.h"
NS_ASSUME_NONNULL_BEGIN
// Each engine belongs to one launch. Registration closes at activation.
// Missing and unavailable optional modules never participate in enforcement.
@interface LCHookEngine : NSObject
+ (instancetype)sharedEngine;
- (BOOL)registerModule:(id<LCPrivacyModule>)module;
- (NSDictionary<NSString *, NSString *> *)activate:(LCPrivacyContext *)context;
@end
NS_ASSUME_NONNULL_END
