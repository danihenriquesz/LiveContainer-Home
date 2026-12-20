//
//  SecItem.m
//  LiveContainer
//
//  Created by s s on 2024/11/29.
//
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import "Privacy/LCKeychainGroupRegistry.h"
#ifndef LC_PRIVACY_TESTING
#import <LocalAuthentication/LocalAuthentication.h>
#import "../../litehook/src/litehook.h"
#endif


static OSStatus (*orig_SecItemAdd)(CFDictionaryRef attributes, CFTypeRef *result) = SecItemAdd;
static OSStatus (*orig_SecItemCopyMatching)(CFDictionaryRef query, CFTypeRef *result) = SecItemCopyMatching;
static OSStatus (*orig_SecItemUpdate)(CFDictionaryRef query, CFDictionaryRef attributesToUpdate) = SecItemUpdate;
static OSStatus (*orig_SecItemDelete)(CFDictionaryRef query) = SecItemDelete;
static SecKeyRef (*orig_SecKeyCreateRandomKey)(CFDictionaryRef parameters, CFErrorRef *error) = SecKeyCreateRandomKey;
static SecKeyRef (*orig_SecKeyCreateWithData)(CFDataRef keyData, CFDictionaryRef parameters, CFErrorRef *error) = SecKeyCreateWithData;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static OSStatus (*orig_SecKeyGeneratePair)(CFDictionaryRef query, SecKeyRef *publicKey, SecKeyRef *privateKey) = SecKeyGeneratePair;
#pragma clang diagnostic pop

// Resolve the group once in the host, before executing any guest code. Nil is
// the explicit "deny" policy, never permission to query the default groups.
static NSString *accessGroup;

static NSMutableDictionary *scoped(CFDictionaryRef input) {
    NSDictionary *attributes = (__bridge NSDictionary *)input;
    if (!accessGroup || ![attributes isKindOfClass:NSDictionary.class]) return nil;
    // Reference-based selectors cannot establish a group intersection here.
    if (attributes[(__bridge id)kSecValuePersistentRef] || attributes[(__bridge id)kSecMatchItemList]) return nil;
    NSMutableDictionary *copy = [attributes mutableCopy];
    copy[(__bridge id)kSecAttrAccessGroup] = accessGroup;
    return copy;
}

// A rejected scoped request is final. In particular errSecParam is never
// retried with the unmodified query. Do not retain guest item data in logs.
static OSStatus new_SecItemAdd(CFDictionaryRef attributes, CFTypeRef *result) {
    NSDictionary *copy = scoped(attributes);
    if (!copy) return errSecMissingEntitlement;
    return orig_SecItemAdd((__bridge CFDictionaryRef)copy, result);
}

static OSStatus new_SecItemCopyMatching(CFDictionaryRef query, CFTypeRef *result) {
    NSDictionary *copy = scoped(query);
    if (!copy) return errSecMissingEntitlement;
    return orig_SecItemCopyMatching((__bridge CFDictionaryRef)copy, result);
}

static OSStatus new_SecItemUpdate(CFDictionaryRef query, CFDictionaryRef attributesToUpdate) {
    NSDictionary *copy = scoped(query);
    NSDictionary *changes = (__bridge NSDictionary *)attributesToUpdate;
    if (!copy || ![changes isKindOfClass:NSDictionary.class]) return errSecMissingEntitlement;
    // The group belongs in the search, not in the mutable attribute list.
    NSMutableDictionary *safe = [changes mutableCopy];
    [safe removeObjectForKey:(__bridge id)kSecAttrAccessGroup];
    if (!safe.count) return errSecParam;
    return orig_SecItemUpdate((__bridge CFDictionaryRef)copy, (__bridge CFDictionaryRef)safe);
}

static OSStatus new_SecItemDelete(CFDictionaryRef query) {
    NSDictionary *copy = scoped(query);
    if (!copy) return errSecMissingEntitlement;
    return orig_SecItemDelete((__bridge CFDictionaryRef)copy);
}

// An asymmetric key request may contain separate private/public dictionaries.
// Scope both without mutating input. Return the original CFError unchanged.
static NSDictionary *keyParameters(CFDictionaryRef input) {
    NSMutableDictionary *copy = scoped(input);
    if (!copy) return nil;
    for (id key in @[(__bridge id)kSecPrivateKeyAttrs, (__bridge id)kSecPublicKeyAttrs]) {
        if (!copy[key]) continue;
        NSDictionary *nested = scoped((__bridge CFDictionaryRef)copy[key]);
        if (!nested) return nil;
        copy[key] = nested;
    }
    return copy;
}

static SecKeyRef deniedKey(CFErrorRef *error) {
    if (error) *error = CFErrorCreate(NULL, kCFErrorDomainOSStatus, errSecMissingEntitlement, NULL);
    return NULL;
}

static SecKeyRef new_SecKeyCreateRandomKey(CFDictionaryRef parameters, CFErrorRef *error) {
    NSDictionary *copy = keyParameters(parameters);
    if (!copy) return deniedKey(error);
    return orig_SecKeyCreateRandomKey((__bridge CFDictionaryRef)copy, error);
}

static SecKeyRef new_SecKeyCreateWithData(CFDataRef keyData, CFDictionaryRef parameters, CFErrorRef *error) {
    NSDictionary *copy = keyParameters(parameters);
    if (!copy) return deniedKey(error);
    return orig_SecKeyCreateWithData(keyData, (__bridge CFDictionaryRef)copy, error);
}

static OSStatus new_SecKeyGeneratePair(CFDictionaryRef query, SecKeyRef *publicKey, SecKeyRef *privateKey) {
    NSDictionary *copy = keyParameters(query);
    if (!copy) return errSecMissingEntitlement;
    return orig_SecKeyGeneratePair((__bridge CFDictionaryRef)copy, publicKey, privateKey);
}

#ifndef LC_PRIVACY_TESTING
BOOL SecItemGuestHooksInit(NSInteger slot, NSString *owner, BOOL allowed) {
    if (!LCVerifyOwner(slot, owner)) return NO;
    NSString *group = LCGroupName(slot);
    if (!group) return NO;
    LAContext *context = [LAContext new];
    context.interactionNotAllowed = YES;
    NSDictionary *probe = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: @"com.kdt.livecontainer.privacy.probe",
        (__bridge id)kSecAttrAccessGroup: group,
        (__bridge id)kSecUseAuthenticationContext: context
    };
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)probe, NULL);
    if (status != errSecSuccess && status != errSecItemNotFound) return NO;
    accessGroup = allowed ? group : nil;

    // Existing litehook backend. It has no success return value. Hardware
    // tests must check coverage independently of this preflight.
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, SecItemAdd, new_SecItemAdd, nil);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, SecItemCopyMatching, new_SecItemCopyMatching, nil);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, SecItemUpdate, new_SecItemUpdate, nil);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, SecItemDelete, new_SecItemDelete, nil);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, SecKeyCreateRandomKey, new_SecKeyCreateRandomKey, nil);
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, SecKeyCreateWithData, new_SecKeyCreateWithData, nil);
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    litehook_rebind_symbol(LITEHOOK_REBIND_GLOBAL, SecKeyGeneratePair, new_SecKeyGeneratePair, nil);
#pragma clang diagnostic pop
    return YES;
}
#endif
