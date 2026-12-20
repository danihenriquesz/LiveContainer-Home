// Compile the actual policy, profile manager, registry and seven wrappers.
// Security.framework calls in this test are replaced by an in-memory store.
// No keychain item, device, entitlement or injected framework is required.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <LocalAuthentication/LocalAuthentication.h>
#import "../../LiveContainer/LCSharedUtils.h"
#import "../../LiveContainer/Tweaks/Privacy/LCDeviceProfileManager.h"
#import "../../LiveContainer/Tweaks/Privacy/LCFileIsolation.h"
#import "../../LiveContainer/Tweaks/Privacy/LCProfileStore.h"
#import "../../LiveContainer/Tweaks/Privacy/LCHookEngine.h"
#define LC_PRIVACY_TESTING 1
#import "../../LiveContainer/Tweaks/SecItem.m"
#include <assert.h>

static NSURL *root;
static NSMutableDictionary *markers;
static NSMutableSet *populated;
static BOOL rejectDelete;
static NSUInteger reads;
#define ATTR(a) ((__bridge id)(a))
#define INPUT(d) ((__bridge CFDictionaryRef)(d))

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-implementation"
@implementation LCSharedUtils
+ (NSURL *)appGroupPath { return root; }
+ (NSString *)teamIdentifier { return @"UNIT"; }
@end
#pragma clang diagnostic pop

// Test double for the manager's group metadata and scoped class queries.
static OSStatus fakeLookup(CFDictionaryRef ref, CFTypeRef *value) {
    NSDictionary *query = (__bridge NSDictionary *)ref;
    NSString *group = query[ATTR(kSecAttrAccessGroup)];
    assert(group != nil);
    if ([group isEqual:LCGroupName(0)]) {
        NSData *bytes = markers[query[ATTR(kSecAttrAccount)]];
        if (!bytes) return errSecItemNotFound;
        if (value) *value = CFBridgingRetain(bytes);
        return errSecSuccess;
    }
    LAContext *context = query[ATTR(kSecUseAuthenticationContext)];
    assert(context.interactionNotAllowed);
    if ([group isEqual:LCGroupName(1)]) return errSecMissingEntitlement;
    return [populated containsObject:group] ? errSecSuccess : errSecItemNotFound;
}
static OSStatus fakeClaim(CFDictionaryRef ref, CFTypeRef *value) {
    NSDictionary *query = (__bridge NSDictionary *)ref;
    assert([query[ATTR(kSecAttrAccessGroup)] isEqual:LCGroupName(0)]);
    NSString *key = query[ATTR(kSecAttrAccount)];
    if (markers[key]) return errSecDuplicateItem;
    markers[key] = query[ATTR(kSecValueData)];
    return errSecSuccess;
}
static OSStatus fakeDelete(CFDictionaryRef ref) {
    NSDictionary *query = (__bridge NSDictionary *)ref;
    NSString *group = query[ATTR(kSecAttrAccessGroup)];
    assert(group);
    if (rejectDelete) return errSecInteractionNotAllowed;
    if ([group isEqual:LCGroupName(0)]) [markers removeObjectForKey:query[ATTR(kSecAttrAccount)]];
    else [populated removeObject:group];
    return errSecSuccess;
}
#define SecItemCopyMatching fakeLookup
#define SecItemAdd fakeClaim
#define SecItemDelete fakeDelete
#import "../../LiveContainer/Tweaks/Privacy/LCKeychainGroupRegistry.m"
#undef SecItemCopyMatching
#undef SecItemAdd
#undef SecItemDelete

// Reject every operation with the same errors that triggered the old retries.
static OSStatus reject(CFDictionaryRef query) {
    ++reads;
    NSDictionary *q = (__bridge NSDictionary *)query;
    assert([q[ATTR(kSecAttrAccessGroup)] isEqual:@"A"]);
    for (id key in @[ATTR(kSecPrivateKeyAttrs), ATTR(kSecPublicKeyAttrs)]) {
        if (q[key]) assert([q[key][ATTR(kSecAttrAccessGroup)] isEqual:@"A"]);
    }
    return errSecParam;
}
static OSStatus rejectItem(CFDictionaryRef q, CFTypeRef *out) { return reject(q); }
static OSStatus rejectChange(CFDictionaryRef q, CFDictionaryRef change) {
    assert(![(__bridge NSDictionary *)change objectForKey:ATTR(kSecAttrAccessGroup)]);
    return reject(q);
}
static SecKeyRef rejectKey(CFDictionaryRef q, CFErrorRef *out) {
    reject(q);
    if (out) *out = CFErrorCreate(NULL, kCFErrorDomainOSStatus, errSecParam, NULL);
    return NULL;
}
static SecKeyRef rejectData(CFDataRef bytes, CFDictionaryRef q, CFErrorRef *out) {
    return rejectKey(q, out);
}
static OSStatus rejectPair(CFDictionaryRef q, SecKeyRef *pub, SecKeyRef *priv) { return reject(q); }

static void verifyRequests(void) {
    orig_SecItemAdd = rejectItem;
    orig_SecItemCopyMatching = rejectItem;
    orig_SecItemUpdate = rejectChange;
    orig_SecItemDelete = reject;
    orig_SecKeyCreateRandomKey = rejectKey;
    orig_SecKeyCreateWithData = rejectData;
    orig_SecKeyGeneratePair = rejectPair;
    accessGroup = @"A";
    NSDictionary *foreign = @{ATTR(kSecAttrAccessGroup): @"B", ATTR(kSecAttrLabel): @"label"};
    NSDictionary *keys = @{ATTR(kSecPrivateKeyAttrs): foreign, ATTR(kSecPublicKeyAttrs): foreign};
    assert(new_SecItemAdd(INPUT(foreign), NULL) == errSecParam && reads == 1);
    assert(new_SecItemCopyMatching(INPUT(foreign), NULL) == errSecParam && reads == 2);
    assert(new_SecItemUpdate(INPUT(foreign), INPUT(foreign)) == errSecParam && reads == 3);
    assert(new_SecItemDelete(INPUT(foreign)) == errSecParam && reads == 4);
    CFErrorRef error = NULL;
    assert(!new_SecKeyCreateRandomKey(INPUT(keys), &error) && reads == 5 && error);
    assert(CFErrorGetCode(error) == errSecParam);
    CFRelease(error); error = NULL;
    assert(!new_SecKeyCreateWithData(NULL, INPUT(keys), &error) && reads == 6 && error);
    CFRelease(error);
    assert(new_SecKeyGeneratePair(INPUT(keys), NULL, NULL) == errSecParam && reads == 7);
    assert([foreign[ATTR(kSecAttrAccessGroup)] isEqual:@"B"]);
    NSDictionary *persistent = @{ATTR(kSecValuePersistentRef): [NSData data]};
    assert(new_SecItemDelete(INPUT(persistent)) == errSecMissingEntitlement && reads == 7);
    accessGroup = nil;
    assert(new_SecItemCopyMatching(INPUT(foreign), NULL) == errSecMissingEntitlement && reads == 7);
    puts("OK: 7 scoped operations, no retries, original errors, nested attributes, invalid references, disabled access");
}

@interface ExampleModule : NSObject <LCPrivacyModule>
@property(nonatomic, copy) NSString *moduleIdentifier;
@property(nonatomic) NSInteger calls;
@end
@implementation ExampleModule
- (BOOL)isAvailableForContext:(LCPrivacyContext *)context {
    return ![self.moduleIdentifier isEqual:@"absent"];
}
- (BOOL)activateForContext:(LCPrivacyContext *)context error:(NSError **)error {
    ++self.calls;
    if ([self.moduleIdentifier isEqual:@"exception"]) {
        @throw [NSException exceptionWithName:@"Testing" reason:nil userInfo:nil];
    }
    return ![self.moduleIdentifier isEqual:@"failure"];
}
@end

static void verifyModules(NSDictionary *profile, NSString *home) {
    NSMutableDictionary *edit = [profile mutableCopy];
    NSMutableDictionary *flags = [@{@"absent": @YES, @"external": @YES, @"failure": @YES,
                                      @"exception": @YES, @"missing": @YES, @"off": @NO} mutableCopy];
    edit[@"modules"] = flags;
    LCPrivacyContext *first = [[LCPrivacyContext alloc] initWithProfile:edit parentHome:home group:3 extension:NO];
    flags[@"external"] = @NO;
    assert([first isEnabled:@"external"]);
    LCHookEngine *engine = [LCHookEngine new];
    ExampleModule *external = nil;
    for (NSString *name in @[@"absent", @"exception", @"failure", @"off", @"external"]) {
        ExampleModule *module = [ExampleModule new];
        module.moduleIdentifier = name;
        if ([name isEqual:@"external"]) external = module;
        assert([engine registerModule:module] && ![engine registerModule:module]);
    }
    NSDictionary *report = [engine activate:first];
    assert([report[@"exception"] isEqual:@"failed"] && [report[@"failure"] isEqual:@"failed"]);
    assert([report[@"missing"] isEqual:@"unknown"] && [report[@"absent"] isEqual:@"unavailable"]);
    assert([report[@"off"] isEqual:@"disabled"] && [report[@"external"] isEqual:@"active"]);
    assert([engine activate:first] == report && external.calls == 1);
    LCPrivacyContext *second = [[LCPrivacyContext alloc] initWithProfile:edit parentHome:home group:4 extension:YES];
    LCHookEngine *another = [LCHookEngine new];
    assert([another registerModule:external]);
    assert([[another activate:second][@"external"] isEqual:@"disabled"] && external.calls == 1);
    puts("OK: independent module flags, external registration, immutable snapshots, unknown/unavailable/failed modules, one activation");
}

static void verifyManager(void) {
    NSString *a = LCEnsureDirectories(root.path, @[@"A"]);
    NSString *b = LCEnsureDirectories(root.path, @[@"B"]);
    assert(a && b && LCPrepareHome(a,YES) && LCPrepareHome(b,YES));
    NSURL *url = [NSURL fileURLWithPath:a isDirectory:YES];
    NSString *info = [a stringByAppendingPathComponent:@"LCContainerInfo.plist"];
    NSDictionary *legacy = @{@"keychainGroupId": @2, @"name": @"1.1.2", @"isolateAppGroup": @YES,
                             @"other": @42, @"spoofedIdentifierForVendor": NSUUID.UUID.UUIDString};
    assert(LCWriteDictionary(legacy, info));
    assert(!LCPrivacyClearKeychain(url, NO));
    [populated addObject:LCGroupName(2)];
    NSDictionary *one = LCPrivacyPrepare(a, @"A");
    NSDictionary *profile = one[@"profile"];
    assert([one[@"slot"] isEqual:@3] && [profile[@"schemaVersion"] isEqual:@1]);
    assert([LCReadDictionary(info)[@"legacyKeychainGroupId"] isEqual:@2]);
    assert([LCReadDictionary(info)[@"other"] isEqual:@42]);
    assert([LCReadDictionary(info)[@"spoofedIdentifierForVendor"] isEqual:legacy[@"spoofedIdentifierForVendor"]]);
    assert([LCPrivacyPrepare(a, @"A") isEqual:one]);
    assert(LCPrivacyExtension(one, a) && !LCPrivacyExtension(one, b));
    NSMutableDictionary *forged = [one mutableCopy];
    forged[@"slot"] = @2;
    assert(!LCPrivacyExtension(forged, a));
    assert(LCWriteDictionary(LCReadDictionary(info), [b stringByAppendingPathComponent:@"LCContainerInfo.plist"]));
    NSDictionary *two = LCPrivacyPrepare(b, @"B");
    assert([two[@"slot"] isEqual:@4] && ![two[@"profile"][@"containerID"] isEqual:profile[@"containerID"]]);
    assert(!LCPrivacyClearKeychain(url, NO));
    NSString *management = [root.path stringByAppendingPathComponent:@"LiveContainer/Privacy"];
    NSString *file = [management stringByAppendingPathComponent:
        [NSString stringWithFormat:@"Profiles/%@.plist", profile[@"profileID"]]];
    NSData *bytes = [NSData dataWithContentsOfFile:file];
    assert(bytes.length > 8 && !memcmp(bytes.bytes,"bplist00",8));
    NSMutableDictionary *edit = [profile mutableCopy];
    edit[@"displayName"] = @"Revised";
    assert(LCPrivacySaveProfile(url, edit, 1));
    assert(!LCPrivacySaveProfile(url, edit, 1));
    assert(!LCPrivacySaveProfile(url, two[@"profile"], 1));
    assert([LCPrivacyPrepare(a, @"A")[@"profile"][@"revision"] isEqual:@2]);
    assert([profile[@"revision"] isEqual:@1]);
    assert(LCPrivacySaveSettings(url, @{@"isolateAppGroup": @NO}));
    assert([LCPrivacyPrepare(a, @"A")[@"profile"][@"modules"][@"lc.appGroups"] isEqual:@NO]);
    assert([LCReadDictionary(info)[@"other"] isEqual:@42]);
    verifyModules(profile, a);
    [populated addObject:LCGroupName(3)];
    [populated addObject:LCGroupName(4)];
    assert(!LCResetOwnedGroup(3, two[@"profile"][@"containerID"], NO));
    rejectDelete = YES;
    assert(!LCResetOwnedGroup(3, profile[@"containerID"], NO));
    rejectDelete = NO;
    assert(LCResetOwnedGroup(3, profile[@"containerID"], NO));
    assert(![populated containsObject:LCGroupName(3)] && [populated containsObject:LCGroupName(4)]);
    assert([populated containsObject:LCGroupName(2)] && LCVerifyOwner(3, profile[@"containerID"]));
    assert([[NSData data] writeToFile:file atomically:YES]);
    assert(!LCPrivacyPrepare(a, @"A") && LCPrivacyPrepare(b, @"B"));
    puts("OK: migration, duplicate metadata, app/extension ownership, binary plist, revision conflict, reset A leaves B, corrupt input");
}

int main(void) {
    @autoreleasepool {
        root = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]
                          isDirectory:YES];
        assert([NSFileManager.defaultManager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:nil]);
        markers = [NSMutableDictionary dictionary];
        populated = [NSMutableSet set];
        @try {
            verifyRequests();
            verifyManager();
        } @finally {
            [NSFileManager.defaultManager removeItemAtURL:root error:nil];
        }
    }
    return 0;
}
