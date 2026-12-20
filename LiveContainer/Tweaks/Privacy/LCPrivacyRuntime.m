// One entry point for app and LivePlugIn. The host supplies a verified
// snapshot. Optional modules cannot replace mandatory storage guards.
#import "LCPrivacyRuntime.h"
#import "../../utils.h"
#import "../Tweaks.h"

static NSDictionary *activeSnapshot;
static NSString *groupRoot;

NSDictionary *LCPrivacySnapshot(void) { return activeSnapshot; }
NSString *LCGuestGroupRoot(void) { return groupRoot; }

// Store a single App Groups root for the whole process. Extensions receive
// a security-scoped bookmark to precisely this directory from the parent.
static NSString *resolveGroupRoot(LCPrivacyContext *context) {
    if (![context.profile[@"modules"][@"lc.appGroups"] isEqual:@NO]) {
        return LCEnsureDirectories(context.parentHome, @[@"LCAppGroup"]);
    }
    if (NSUserDefaults.lcAppGroupPath.length) {
        return LCEnsureDirectories(NSUserDefaults.lcAppGroupPath, @[@"LiveContainer", @"Data", @"AppGroup"]);
    }
    const char *path = getenv("LC_HOME_PATH");
    return path ? LCEnsureDirectories(@(path), @[@"Documents", @"Data", @"AppGroup"]) : nil;
}

NSString *LCPrivacyStart(NSDictionary *snapshot, BOOL extension) {
    if (activeSnapshot || !snapshot) return @"Missing or duplicate container privacy configuration.";
    LCPrivacyContext *context = [[LCPrivacyContext alloc] initWithProfile:snapshot[@"profile"]
        parentHome:snapshot[@"home"] group:[snapshot[@"slot"] integerValue] extension:extension];
    if (!context) return @"Cannot validate the container privacy profile.";
    @try {
        if (extension) {
            groupRoot = snapshot[@"groupRoot"];
            if (![groupRoot isKindOfClass:NSString.class] || !LCEnsureDirectories(groupRoot, @[]))
                return @"Unable to access the parent App Groups directory.";
        } else {
            groupRoot = resolveGroupRoot(context);
        }
        if (!groupRoot) return @"Cannot prepare the container's App Groups directory.";
        if (!NSFMGuestHooksInit(extension)) return @"File isolation is unavailable on this system.";
        // Disabling optional profiles never disables isolation. The separate
        // Keychain toggle can deny all access, never enable a shared fallback.
        BOOL allow = ![context.profile[@"modules"][@"lc.keychain"] isEqual:@NO];
        if (!SecItemGuestHooksInit(context.keychainGroup, context.containerID, allow))
            return @"Cannot verify Keychain ownership or access. Check this installation's signing groups.";
        NSMutableDictionary *envelope = [snapshot mutableCopy];
        envelope[@"groupRoot"] = groupRoot;
        activeSnapshot = [envelope copy];
        [LCHookEngine.sharedEngine activate:context];
        return nil;
    } @catch (NSException *exception) {
        return @"Could not initialize mandatory container isolation.";
    }
}
