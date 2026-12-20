// The management directory is outside guest homes. Never choose an access
// group from imported metadata. A copy has a different directory identity.
#import "LCDeviceProfileManager.h"
#import "LCFileIsolation.h"
#import "LCProfileStore.h"
#import "LCKeychainGroupRegistry.h"
#import "../../LCSharedUtils.h"
#include <signal.h>

static NSString *managementRoot(void) {
    NSString *root = LCSharedUtils.appGroupPath.path;
    if (root) return LCEnsureDirectories(root, @[@"LiveContainer", @"Privacy"]);
    const char *path = getenv("LC_HOME_PATH") ?: getenv("HOME");
    if (!path) return nil;
    return LCEnsureDirectories(@(path), @[@"Library", @"Application Support", @"LiveContainer", @"Privacy"]);
}

// The host may move a directory between private and shared storage. A folder
// name or a UUID from the guest alone cannot authorize adoption of a group.
static NSString *directoryIdentity(NSString *home) {
    int fd = LCOpenRoot(home.fileSystemRepresentation);
    if (fd < 0) return nil;
    struct stat s;
    int status = fstat(fd, &s);
    close(fd);
    if (status) return nil;
    return [NSString stringWithFormat:@"%llu.%llu.%lld.%ld", (unsigned long long)s.st_dev,
            (unsigned long long)s.st_ino, (long long)s.st_birthtimespec.tv_sec, s.st_birthtimespec.tv_nsec];
}

static BOOL missing(NSString *path) {
    struct stat s;
    return lstat(path.fileSystemRepresentation, &s) != 0 && errno == ENOENT;
}

typedef BOOL (^LCTransaction)(NSString *root, NSMutableDictionary *records, NSString *index);
static BOOL locked(LCTransaction transaction) {
    NSString *root = managementRoot();
    if (!root) return NO;
    int dir = LCOpenRoot(root.fileSystemRepresentation);
    if (dir < 0) return NO;
    int lock = LCLockDirectory(dir, "Profile.lock", LOCK_EX);
    close(dir);
    if (lock < 0) return NO;
    @try {
        NSString *index = [root stringByAppendingPathComponent:@"KeychainRegistry.plist"];
        NSMutableDictionary *records = missing(index) ? [NSMutableDictionary dictionary] :
            [LCReadDictionary(index) mutableCopy];
        if (!records || records.count > LCGroupCount) return NO;
        NSMutableSet *slots = [NSMutableSet set];
        NSMutableSet *owners = [NSMutableSet set];
        for (NSDictionary *entry in records.allValues) {
            if (![entry isKindOfClass:NSDictionary.class] || !LCValidUUID(entry[@"containerID"]) ||
                !LCValidUUID(entry[@"profileID"]) || ![entry[@"slot"] isKindOfClass:NSNumber.class] ||
                !LCValidGroup([entry[@"slot"] longLongValue]) ||
                ![entry[@"slot"] isEqual:@([entry[@"slot"] integerValue])] ||
                ![entry[@"processes"] isKindOfClass:NSArray.class] ||
                [slots containsObject:entry[@"slot"]] || [owners containsObject:entry[@"containerID"]]) return NO;
            [slots addObject:entry[@"slot"]];
            [owners addObject:entry[@"containerID"]];
        }
        return transaction(root, records, index);
    } @catch (NSException *exception) {
        return NO;
    } @finally {
        close(lock);
    }
}

// Short-lived, nonblocking registry lock. Do not retain an App Group file
// lock while suspended. Unknown process state blocks destructive actions.
static NSArray *liveProcesses(NSDictionary *entry) {
    NSMutableArray *live = [NSMutableArray array];
    for (NSNumber *number in entry[@"processes"]) {
        if (![number isKindOfClass:NSNumber.class] || number.intValue < 1) return @[@1];
        if (!kill(number.intValue, 0) || errno != ESRCH) [live addObject:number];
    }
    return live;
}

static BOOL markInUse(NSMutableDictionary *entry, NSMutableDictionary *records,
                      NSString *key, NSString *index) {
    NSMutableArray *pids = [liveProcesses(entry) mutableCopy];
    if (![pids containsObject:@(getpid())]) [pids addObject:@(getpid())];
    entry[@"processes"] = pids;
    records[key] = entry;
    return LCWriteDictionary(records, index);
}

static NSString *metadataPath(NSString *home) {
    return [home stringByAppendingPathComponent:@"LCContainerInfo.plist"];
}

static BOOL LCWriteContainerReference(NSString *home, NSDictionary *entry, NSDictionary *metadata) {
    NSMutableDictionary *updated = [metadata mutableCopy];
    if (![updated[@"privacyContainerID"] isEqual:entry[@"containerID"]] && updated[@"keychainGroupId"]) {
        updated[@"legacyKeychainGroupId"] = updated[@"keychainGroupId"];
    }
    updated[@"privacyContainerID"] = entry[@"containerID"];
    updated[@"privacyProfileID"] = entry[@"profileID"];
    updated[@"keychainGroupId"] = entry[@"slot"];
    return [updated isEqual:metadata] || LCWriteDictionary(updated, metadataPath(home));
}

NSDictionary *LCPrivacyPrepare(NSString *home, NSString *folder) {
    if (!LCPrivacyComponent(folder)) return nil;
    __block NSDictionary *result;
    BOOL ok = locked(^BOOL(NSString *root, NSMutableDictionary *records, NSString *index) {
        NSString *key = directoryIdentity(home);
        if (!key) return NO;
        NSString *path = metadataPath(home);
        NSDictionary *metadata = missing(path) ? @{} : LCReadDictionary(path);
        if (!metadata) return NO;
        LCProfileStore *store = [[LCProfileStore alloc] initWithDirectory:root];
        NSMutableDictionary *entry = [records[key] mutableCopy];
        NSDictionary *profile;
        if (!entry) {
            bool reserved[LCGroupCount] = {0};
            for (NSDictionary *other in records.allValues) reserved[[other[@"slot"] integerValue]] = true;
            NSString *owner = NSUUID.UUID.UUIDString;
            profile = [store createForContainer:owner metadata:metadata];
            if (!profile) return NO;
            NSInteger slot = LCReserveGroup(owner, reserved);
            if (!LCValidGroup(slot)) return NO;
            entry = [@{@"slot": @(slot), @"containerID": owner, @"profileID": profile[@"profileID"],
                       @"processes": @[]} mutableCopy];
            // Persist the claim before updating the guest's informational copy.
            records[key] = entry;
            if (!LCWriteDictionary(records, index)) return NO;
        } else {
            profile = [store readProfile:entry[@"profileID"] owner:entry[@"containerID"]];
        }
        if (!profile || !LCVerifyOwner([entry[@"slot"] integerValue], entry[@"containerID"]) ||
            !LCWriteContainerReference(home, entry, metadata) || !markInUse(entry, records, key, index)) return NO;
        result = @{@"profile": profile, @"slot": entry[@"slot"], @"directory": key, @"home": home};
        return YES;
    });
    return ok ? result : nil;
}

NSDictionary *LCPrivacyExtension(NSDictionary *snapshot, NSString *parentHome) {
    if (![snapshot isKindOfClass:NSDictionary.class] || ![snapshot[@"home"] isEqual:parentHome] ||
        ![snapshot[@"directory"] isKindOfClass:NSString.class] ||
        ![snapshot[@"profile"] isKindOfClass:NSDictionary.class]) return nil;
    // LivePlugIn has scoped bookmarks for its own data and the shared App
    // Groups directory. It does not need read access to the entire parent.
    BOOL ok = locked(^BOOL(NSString *root, NSMutableDictionary *records, NSString *index) {
        NSString *key = snapshot[@"directory"];
        NSMutableDictionary *entry = [records[key] mutableCopy];
        NSDictionary *profile = snapshot[@"profile"];
        if (!entry || ![entry[@"slot"] isEqual:snapshot[@"slot"]] ||
            ![entry[@"containerID"] isEqual:profile[@"containerID"]] ||
            ![entry[@"profileID"] isEqual:profile[@"profileID"]] ||
            !LCVerifyOwner([entry[@"slot"] integerValue], entry[@"containerID"]) ||
            !liveProcesses(entry).count) return NO;
        return markInUse(entry, records, key, index);
    });
    return ok ? snapshot : nil;
}

BOOL LCPrivacySaveSettings(NSURL *home, NSDictionary *settings) {
    if (!home.isFileURL) return NO;
    return locked(^BOOL(NSString *root, NSMutableDictionary *records, NSString *index) {
        NSString *key = directoryIdentity(home.path);
        if (!key) return NO;
        NSString *path = metadataPath(home.path);
        NSMutableDictionary *metadata = missing(path) ? [NSMutableDictionary dictionary] :
            [LCReadDictionary(path) mutableCopy];
        if (!metadata) return NO;
        for (NSString *name in @[@"appIdentifier", @"name", @"spoofIdentifierForVendor",
                                 @"spoofedIdentifierForVendor", @"isolateAppGroup"]) {
            if (settings[name]) metadata[name] = settings[name];
        }
        NSDictionary *entry = records[key];
        if (entry) {
            LCProfileStore *store = [[LCProfileStore alloc] initWithDirectory:root];
            NSDictionary *old = [store readProfile:entry[@"profileID"] owner:entry[@"containerID"]];
            if (!old) return NO;
            NSNumber *isolate = settings[@"isolateAppGroup"];
            if (isolate && ![old[@"modules"][@"lc.appGroups"] isEqual:isolate]) {
                NSMutableDictionary *edit = [old mutableCopy];
                NSMutableDictionary *flags = [old[@"modules"] mutableCopy];
                flags[@"lc.appGroups"] = isolate;
                edit[@"modules"] = flags;
                edit[@"filesystem"] = @{@"isolateAppGroup": isolate};
                if (![store saveProfile:edit expectedRevision:[old[@"revision"] integerValue]]) return NO;
            }
        }
        return LCWriteDictionary(metadata, path);
    });
}

NSDictionary *LCPrivacyProfileForContainer(NSURL *home) {
    if (!home.isFileURL) return nil;
    __block NSDictionary *result = nil;
    BOOL ok = locked(^BOOL(NSString *root, NSMutableDictionary *records, NSString *index) {
        NSString *key = directoryIdentity(home.path);
        NSDictionary *entry = key ? records[key] : nil;
        if (!entry) return NO;
        LCProfileStore *store = [[LCProfileStore alloc] initWithDirectory:root];
        result = [store readProfile:entry[@"profileID"] owner:entry[@"containerID"]];
        return result != nil;
    });
    return ok ? result : nil;
}

BOOL LCPrivacySaveProfile(NSURL *home, NSDictionary *profile, NSInteger revision) {
    if (!home.isFileURL) return NO;
    return locked(^BOOL(NSString *root, NSMutableDictionary *records, NSString *index) {
        NSString *key = directoryIdentity(home.path);
        NSDictionary *entry = key ? records[key] : nil;
        if (!entry || ![entry[@"containerID"] isEqual:profile[@"containerID"]] ||
            ![entry[@"profileID"] isEqual:profile[@"profileID"]]) return NO;
        LCProfileStore *store = [[LCProfileStore alloc] initWithDirectory:root];
        return [store saveProfile:profile expectedRevision:revision] != nil;
    });
}

BOOL LCPrivacyClearKeychain(NSURL *home, BOOL retire) {
    if (!home.isFileURL) return NO;
    return locked(^BOOL(NSString *root, NSMutableDictionary *records, NSString *index) {
        NSString *key = directoryIdentity(home.path);
        if (!key) return NO;
        NSDictionary *entry = records[key];
        if (!entry) {
            // A never-launched container has no group. Never bulk-delete
            // ambiguous legacy credentials or use a folder label as authority.
            NSString *path = metadataPath(home.path);
            if (missing(path)) return YES;
            NSDictionary *info = LCReadDictionary(path);
            return info && !info[@"keychainGroupId"] && !info[@"privacyContainerID"];
        }
        if (liveProcesses(entry).count ||
            !LCResetOwnedGroup([entry[@"slot"] integerValue], entry[@"containerID"], retire)) return NO;
        if (!retire) return YES;
        [records removeObjectForKey:key];
        if (!LCWriteDictionary(records, index)) return NO;
        NSString *file = [[root stringByAppendingPathComponent:@"Profiles"]
                           stringByAppendingPathComponent:[entry[@"profileID"] stringByAppendingPathExtension:@"plist"]];
        [NSFileManager.defaultManager removeItemAtPath:file error:nil];
        [NSFileManager.defaultManager removeItemAtPath:[file stringByAppendingPathExtension:@"previous"] error:nil];
        return YES;
    });
}

BOOL LCPrivacyClearManagedGroups(void) {
    return locked(^BOOL(NSString *root, NSMutableDictionary *records, NSString *index) {
        for (NSDictionary *entry in records.allValues) {
            if (liveProcesses(entry).count ||
                !LCVerifyOwner([entry[@"slot"] integerValue], entry[@"containerID"])) return NO;
        }
        for (NSDictionary *entry in records.allValues) {
            if (!LCResetOwnedGroup([entry[@"slot"] integerValue], entry[@"containerID"], NO)) return NO;
        }
        return YES;
    });
}
