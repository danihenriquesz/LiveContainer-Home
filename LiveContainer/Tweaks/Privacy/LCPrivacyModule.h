// Registration is for implementations linked into the fork. Configuration
// contains data only. It never names code, image locations or entry points.
#pragma once
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN

@interface LCPrivacyContext : NSObject
@property(nonatomic, readonly, copy) NSString *containerID;
@property(nonatomic, readonly, copy) NSString *profileID;
@property(nonatomic, readonly, copy) NSDictionary *profile;
@property(nonatomic, readonly, copy) NSString *parentHome;
@property(nonatomic, readonly) BOOL isExtension;
@property(nonatomic, readonly) NSInteger keychainGroup;
- (nullable instancetype)initWithProfile:(NSDictionary *)profile
                              parentHome:(NSString *)home
                                   group:(NSInteger)group
                               extension:(BOOL)extension;
- (BOOL)isEnabled:(NSString *)identifier;
- (instancetype)init NS_UNAVAILABLE;
@end

@protocol LCPrivacyModule <NSObject>
@property(nonatomic, readonly, copy) NSString *moduleIdentifier;
- (BOOL)isAvailableForContext:(LCPrivacyContext *)context;
- (BOOL)activateForContext:(LCPrivacyContext *)context error:(NSError **)error;
@end
NS_ASSUME_NONNULL_END
