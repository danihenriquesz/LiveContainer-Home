#import "LCHookEngine.h"
#import "LCPrivacyPolicy.h"

@implementation LCPrivacyContext
- (instancetype)initWithProfile:(NSDictionary *)profile parentHome:(NSString *)home
                          group:(NSInteger)group extension:(BOOL)extension {
    if (!(self = [super init])) return nil;
    if (![profile isKindOfClass:NSDictionary.class] || ![home isKindOfClass:NSString.class] ||
        !home.isAbsolutePath || !LCValidGroup(group) || ![profile[@"schemaVersion"] isEqual:@1]) return nil;
    for (NSString *key in @[@"containerID", @"profileID"]) {
        if (![profile[key] isKindOfClass:NSString.class] ||
            ![[NSUUID alloc] initWithUUIDString:profile[key]]) return nil;
    }
    // Deep immutable snapshot. The caller can safely reuse its editing objects.
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:profile
                       format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    if (!data) return nil;
    _profile = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable
                                                         format:NULL error:nil];
    if (!_profile) return nil;
    _containerID = _profile[@"containerID"];
    _profileID = _profile[@"profileID"];
    _parentHome = [home copy];
    _keychainGroup = group;
    _isExtension = extension;
    return self;
}
- (BOOL)isEnabled:(NSString *)identifier {
    NSDictionary *flags = self.profile[@"modules"];
    return [self.profile[@"enabled"] isEqual:@YES] && [flags isKindOfClass:NSDictionary.class] &&
        [flags[identifier] isEqual:@YES];
}
@end

@implementation LCHookEngine {
    NSMutableDictionary<NSString *, id<LCPrivacyModule>> *_registered;
    NSDictionary *_results;
    BOOL _sealed;
}
+ (instancetype)sharedEngine {
    static LCHookEngine *engine;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ engine = [LCHookEngine new]; });
    return engine;
}
- (instancetype)init {
    if ((self = [super init])) _registered = [NSMutableDictionary dictionary];
    return self;
}
- (BOOL)registerModule:(id<LCPrivacyModule>)module {
    @try {
        NSString *name = [module.moduleIdentifier copy];
        if (![name isKindOfClass:NSString.class] || !name.length || name.length > 128 ||
            [name hasPrefix:@"lc."]) return NO;
        @synchronized (self) {
            if (_sealed || _registered[name]) return NO;
            _registered[name] = module;
            return YES;
        }
    } @catch (NSException *exception) {
        return NO;
    }
}
- (NSDictionary *)activate:(LCPrivacyContext *)context {
    @synchronized (self) {
        if (_sealed) return _results ?: @{};
        _sealed = YES;
        NSMutableDictionary *results = [NSMutableDictionary dictionary];
        NSDictionary *flags = context.profile[@"modules"];
        if ([flags isKindOfClass:NSDictionary.class]) {
            for (NSString *name in flags) {
                if ([name isEqual:@"lc.appGroups"] || [name isEqual:@"lc.keychain"]) continue;
                if (!_registered[name]) results[name] = @"unknown";
            }
        }
        for (NSString *name in [_registered.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            if (![context isEnabled:name]) {
                results[name] = @"disabled";
                continue;
            }
            @try {
                id<LCPrivacyModule> module = _registered[name];
                NSError *error = nil;
                if (![module isAvailableForContext:context]) results[name] = @"unavailable";
                else results[name] = [module activateForContext:context error:&error] ? @"active" : @"failed";
            } @catch (NSException *exception) {
                // A faulty optional module must not suppress the next one.
                results[name] = @"failed";
            }
        }
        _results = [results copy];
        return _results;
    }
}
@end
