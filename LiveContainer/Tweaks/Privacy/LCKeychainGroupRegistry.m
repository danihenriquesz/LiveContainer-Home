// Access groups are provisioned by iOS. Never infer ownership from a guest
// plist or from an alias attached to just one kind of keychain item.
#import "LCKeychainGroupRegistry.h"
#import "LCProfileStore.h"
#import "../../LCSharedUtils.h"
#import <Security/Security.h>
#import <LocalAuthentication/LocalAuthentication.h>

NSString *LCGroupName(NSInteger slot) {
    NSString *team = LCSharedUtils.teamIdentifier;
    if (!team.length || (slot != LCControlGroup && !LCValidGroup(slot))) return nil;
    NSString *base = [team stringByAppendingString:@".com.kdt.livecontainer.shared"];
    return slot ? [base stringByAppendingFormat:@".%ld", (long)slot] : base;
}

static NSArray *itemClasses(void) {
    // An identity is a key/certificate pair, not a separately deletable class.
    return @[(__bridge id)kSecClassGenericPassword, (__bridge id)kSecClassInternetPassword,
             (__bridge id)kSecClassKey, (__bridge id)kSecClassCertificate];
}

static NSDictionary *scopedClass(id cls, NSString *group) {
    return @{(__bridge id)kSecClass: cls, (__bridge id)kSecAttrAccessGroup: group,
             (__bridge id)kSecAttrSynchronizable: (__bridge id)kSecAttrSynchronizableAny};
}

static LCSlotState stateOfGroup(NSString *group) {
    if (!group) return LCSlotUnavailable;
    // A background ownership check must not prompt for authentication.
    LAContext *context = [LAContext new];
    context.interactionNotAllowed = YES;
    for (id cls in itemClasses()) {
        NSMutableDictionary *q = [scopedClass(cls, group) mutableCopy];
        q[(__bridge id)kSecUseAuthenticationContext] = context;
        OSStatus result = SecItemCopyMatching((__bridge CFDictionaryRef)q, NULL);
        if (result == errSecSuccess) return LCSlotOccupied;
        if (result != errSecItemNotFound) return LCSlotUnavailable;
    }
    return LCSlotEmpty;
}

static NSMutableDictionary *marker(NSInteger slot) {
    NSString *control = LCGroupName(LCControlGroup);
    if (!control || !LCValidGroup(slot)) return nil;
    return [@{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrAccessGroup: control,
              (__bridge id)kSecAttrService: @"com.kdt.livecontainer.privacy.reservation.v1",
              (__bridge id)kSecAttrAccount: [@(slot) stringValue]} mutableCopy];
}

BOOL LCVerifyOwner(NSInteger slot, NSString *owner) {
    NSMutableDictionary *query = marker(slot);
    if (!query || !LCValidUUID(owner)) return NO;
    query[(__bridge id)kSecReturnData] = @YES;
    CFTypeRef value = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &value);
    id stored = CFBridgingRelease(value);
    return status == errSecSuccess && [stored isEqual:[owner dataUsingEncoding:NSUTF8StringEncoding]];
}

static LCSlotState tryReserve(unsigned slot, void *context) {
    NSString *owner = (__bridge NSString *)context;
    NSMutableDictionary *entry = marker(slot);
    if (!entry) return LCSlotUnavailable;
    // The marker is unique across app groups/installs sharing these entitlements.
    OSStatus result = SecItemCopyMatching((__bridge CFDictionaryRef)entry, NULL);
    if (result == errSecSuccess) return LCSlotOccupied;
    if (result != errSecItemNotFound) return LCSlotUnavailable;
    LCSlotState state = stateOfGroup(LCGroupName(slot));
    if (state != LCSlotEmpty) return state;
    entry[(__bridge id)kSecValueData] = [owner dataUsingEncoding:NSUTF8StringEncoding];
    entry[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    result = SecItemAdd((__bridge CFDictionaryRef)entry, NULL);
    if (result != errSecSuccess) return LCSlotUnavailable;
    // Protect against another host completing a delete between probe and claim.
    return stateOfGroup(LCGroupName(slot));
}

NSInteger LCReserveGroup(NSString *owner, const bool reserved[LCGroupCount]) {
    if (!LCValidUUID(owner)) return -1;
    return LCFindFreeGroup(reserved, tryReserve, (__bridge void *)owner);
}

BOOL LCResetOwnedGroup(NSInteger slot, NSString *owner, BOOL retire) {
    NSString *group = LCGroupName(slot);
    if (!group || !LCVerifyOwner(slot, owner)) return NO;
    for (id cls in itemClasses()) {
        OSStatus result = SecItemDelete((__bridge CFDictionaryRef)scopedClass(cls, group));
        if (result != errSecSuccess && result != errSecItemNotFound) return NO;
    }
    if (stateOfGroup(group) != LCSlotEmpty) return NO;
    if (!retire) return YES;
    if (!LCVerifyOwner(slot, owner)) return NO;
    return SecItemDelete((__bridge CFDictionaryRef)marker(slot)) == errSecSuccess;
}
