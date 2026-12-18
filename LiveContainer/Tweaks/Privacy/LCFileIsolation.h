// All directory components below a trusted root are opened without following
// symbolic links, including existing directories from imported containers.
#pragma once
#include "LCPrivacyPolicy.h"
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/file.h>
#include <unistd.h>

static inline int LCOpenDirectoryAt(int parent, const char *component) {
    if (!component || !LCValidComponent(component, strlen(component))) {
        errno = EINVAL;
        return -1;
    }
    if (mkdirat(parent, component, 0700) && errno != EEXIST) return -1;
    return openat(parent, component, O_RDONLY | O_CLOEXEC | O_DIRECTORY | O_NOFOLLOW);
}

static inline int LCOpenRoot(const char *path) {
    if (!path || path[0] != '/') return -1;
    return open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
}

static inline int LCLockDirectory(int root, const char *file, int mode) {
    int fd = openat(root, file, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) return -1;
    struct stat status;
    if (fstat(fd, &status) || !S_ISREG(status.st_mode) || status.st_nlink != 1 ||
        flock(fd, mode | LOCK_NB)) {
        close(fd);
        return -1;
    }
    return fd;
}

#ifdef __OBJC__
#import <Foundation/Foundation.h>
BOOL LCPrivacyComponent(NSString *component);
NSString *LCEnsureDirectories(NSString *root, NSArray<NSString *> *parts);
BOOL LCPrepareHome(NSString *home, BOOL migrateTemporaryDirectory);
#endif
