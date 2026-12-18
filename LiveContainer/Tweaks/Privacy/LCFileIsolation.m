#import "LCFileIsolation.h"

BOOL LCPrivacyComponent(NSString *component) {
    return [component isKindOfClass:NSString.class] &&
        LCValidComponent(component.UTF8String, [component lengthOfBytesUsingEncoding:NSUTF8StringEncoding]);
}

NSString *LCEnsureDirectories(NSString *root, NSArray<NSString *> *parts) {
    if (![root isKindOfClass:NSString.class] || !root.isAbsolutePath) return nil;
    int fd = LCOpenRoot(root.fileSystemRepresentation);
    if (fd < 0) return nil;
    NSString *result = root;
    for (NSString *part in parts) {
        int sub = LCPrivacyComponent(part) ? LCOpenDirectoryAt(fd, part.fileSystemRepresentation) : -1;
        close(fd);
        if (sub < 0) return nil;
        result = [result stringByAppendingPathComponent:part];
        fd = sub;
    }
    close(fd);
    return result;
}

BOOL LCPrepareHome(NSString *home, BOOL migrateTemporaryDirectory) {
    if (migrateTemporaryDirectory) {
        // 1.1.2 linked guest tmp to the process tmp. Unlink only that directory
        // entry, never its target. Preserve real tmp directories on upgrade.
        int fd = LCOpenRoot(home.fileSystemRepresentation);
        if (fd < 0) return NO;
        struct stat st;
        BOOL ok = YES;
        if (fstatat(fd, "tmp", &st, AT_SYMLINK_NOFOLLOW) == 0 && S_ISLNK(st.st_mode)) {
            ok = unlinkat(fd, "tmp", 0) == 0;
        }
        close(fd);
        if (!ok) return NO;
    }
    for (NSArray *parts in @[@[@"tmp"], @[@"Library", @"Caches"], @[@"Library", @"Cookies"],
                              @[@"Library", @"Preferences"], @[@"Documents"], @[@"SystemData"]]) {
        if (!LCEnsureDirectories(home, parts)) return NO;
    }
    return YES;
}
