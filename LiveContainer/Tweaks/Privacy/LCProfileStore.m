#import "LCProfileStore.h"
#import "LCFileIsolation.h"
#import "LCPrivacyModule.h"

BOOL LCValidUUID(id value) {
    return [value isKindOfClass:NSString.class] &&
        [[[NSUUID alloc] initWithUUIDString:value].UUIDString isEqual:value];
}

NSDictionary *LCReadDictionary(NSString *path) {
    if (!path) return nil;
    int fd = open(path.fileSystemRepresentation, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) return nil;
    struct stat s;
    NSMutableData *data = nil;
    if (!fstat(fd, &s) && S_ISREG(s.st_mode) && s.st_nlink == 1 && s.st_size > 0 && s.st_size <= 1024*1024) {
        data = [NSMutableData dataWithLength:(NSUInteger)s.st_size];
        size_t used = 0;
        while (used < data.length) {
            ssize_t n = read(fd, (uint8_t *)data.mutableBytes + used, data.length - used);
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0) { data = nil; break; }
            used += (size_t)n;
        }
    }
    close(fd);
    if (!data) return nil;
    id obj = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable
                                                         format:NULL error:nil];
    return [obj isKindOfClass:NSDictionary.class] ? obj : nil;
}

BOOL LCWriteDictionary(NSDictionary *dictionary, NSString *path) {
    if (!dictionary || !path ||
        ![NSPropertyListSerialization propertyList:dictionary isValidForFormat:NSPropertyListBinaryFormat_v1_0]) return NO;
    NSData *bytes = [NSPropertyListSerialization dataWithPropertyList:dictionary
                        format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    if (!bytes || bytes.length > 1024*1024 ||
        ![bytes writeToFile:path options:NSDataWritingAtomic error:nil]) return NO;
    return [dictionary isEqual:LCReadDictionary(path)];
}

static BOOL validProfile(NSDictionary *profile, NSString *identifier, NSString *owner) {
    if (!LCValidUUID(identifier) || !LCValidUUID(owner) ||
        ![profile[@"profileID"] isEqual:identifier] || ![profile[@"containerID"] isEqual:owner] ||
        ![profile[@"schemaVersion"] isEqual:@1] ||
        ![profile[@"revision"] isKindOfClass:NSNumber.class] || [profile[@"revision"] integerValue] < 1 ||
        ![profile[@"displayName"] isKindOfClass:NSString.class] ||
        ![profile[@"createdAt"] isKindOfClass:NSDate.class] || ![profile[@"updatedAt"] isKindOfClass:NSDate.class] ||
        ![profile[@"enabled"] isKindOfClass:NSNumber.class]) return NO;
    for (NSString *key in @[@"identity", @"regionalSettings", @"filesystem", @"deviceTestProfile",
                             @"network", @"keychain", @"modules"]) {
        if (![profile[key] isKindOfClass:NSDictionary.class]) return NO;
    }
    // A malformed mandatory policy must never request shared storage.
    for (NSString *key in @[@"lc.appGroups", @"lc.keychain"]) {
        id flag = profile[@"modules"][key];
        if (![flag isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)flag) != CFBooleanGetTypeID()) return NO;
    }
    // Ignore unsupported module flags at launch. They are retained for newer hosts.
    return YES;
}

@implementation LCProfileStore
- (instancetype)initWithDirectory:(NSString *)directory {
    if (!(self = [super init])) return nil;
    _directory = LCEnsureDirectories(directory, @[@"Profiles"]);
    return _directory ? self : nil;
}
- (NSString *)path:(NSString *)identifier {
    if (!LCValidUUID(identifier)) return nil;
    return [_directory stringByAppendingPathComponent:[identifier stringByAppendingPathExtension:@"plist"]];
}
- (NSDictionary *)createForContainer:(NSString *)owner metadata:(NSDictionary *)settings {
    if (!LCValidUUID(owner)) return nil;
    NSString *identifier = NSUUID.UUID.UUIDString;
    BOOL isolated = !settings[@"isolateAppGroup"] || ![settings[@"isolateAppGroup"] isEqual:@NO];
    NSDate *now = NSDate.date;
    NSDictionary *profile = @{
        @"schemaVersion": @1, @"revision": @1, @"profileID": identifier, @"containerID": owner,
        @"displayName": @"Default", @"enabled": @YES, @"createdAt": now, @"updatedAt": now,
        @"identity": @{}, @"regionalSettings": @{}, @"deviceTestProfile": @{}, @"network": @{},
        @"keychain": @{@"policy": @"exclusive"}, @"filesystem": @{@"isolateAppGroup": @(isolated)},
        @"modules": @{@"lc.appGroups": @(isolated), @"lc.keychain": @YES}
    };
    return LCWriteDictionary(profile, [self path:identifier]) ? profile : nil;
}
- (NSDictionary *)readProfile:(NSString *)identifier owner:(NSString *)owner {
    NSDictionary *profile = LCReadDictionary([self path:identifier]);
    return validProfile(profile, identifier, owner) ? profile : nil;
}
- (NSDictionary *)saveProfile:(NSDictionary *)profile expectedRevision:(NSInteger)revision {
    NSString *identifier = profile[@"profileID"];
    NSString *owner = profile[@"containerID"];
    NSDictionary *old = [self readProfile:identifier owner:owner];
    if (!old || revision < 1 || revision == NSIntegerMax || [old[@"revision"] integerValue] != revision ||
        ![profile[@"revision"] isEqual:@(revision)] || !validProfile(profile, identifier, owner)) return nil;
    NSMutableDictionary *next = [profile mutableCopy];
    next[@"createdAt"] = old[@"createdAt"];
    next[@"updatedAt"] = NSDate.date;
    next[@"revision"] = @(revision + 1);
    NSString *path = [self path:identifier];
    if (!LCWriteDictionary(old, [path stringByAppendingPathExtension:@"previous"]) ||
        !LCWriteDictionary(next, path)) return nil;
    return [self readProfile:identifier owner:owner];
}
@end
