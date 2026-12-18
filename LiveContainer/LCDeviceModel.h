// LiveContainer Home • 2026-12-18
// Model-only compatibility profiles, scoped to an individual guest bundle.
#pragma once
#include <errno.h>
#include <stdbool.h>
#include <string.h>

// Never use arbitrary strings from an imported app as a machine identifier.
static inline const char *LCSelectedMachine(const char *identifier) {
    static const char *const devices[] = {
        "iPhone19,7", "iPhone19,3", "iPhone19,2", "iPhone19,4",
        "iPhone18,2", "iPhone18,1", "iPhone18,3", "iPhone18,4",
        "iPhone18,5", "iPhone17,2", "iPhone17,1", "iPhone17,4",
        "iPhone17,3", "iPhone17,5", "iPhone16,2", "iPhone16,1",
        "iPhone15,5", "iPhone15,4", "iPhone15,3", "iPhone15,2",
        "iPhone14,8", "iPhone14,7", "iPhone14,3", "iPhone14,2",
        "iPhone14,5", "iPhone14,4", "iPhone14,6"
    };
    if (!identifier || !*identifier) return NULL;
    for (size_t i = 0; i < sizeof(devices) / sizeof(devices[0]); ++i) {
        if (strcmp(devices[i], identifier) == 0) return devices[i];
    }
    return NULL;
}

static inline const char *LCNormalizedGuestPath(const char *path) {
    return strncmp(path, "/private/var/", 13) == 0 ? path + 8 : path;
}

static inline bool LCImageInGuest(const char *bundle, const char *image) {
    if (!bundle || !image || bundle[0] != '/' || image[0] != '/') return false;
    bundle = LCNormalizedGuestPath(bundle);
    image = LCNormalizedGuestPath(image);
    size_t length = strlen(bundle);
    return length > 1 && strncmp(bundle, image, length) == 0 &&
           image[length] == '/' && image[length + 1] && !strstr(image, "/../");
}

// Match the read-only sysctl size query, including the terminating NUL.
static inline int LCReadMachine(const char *machine, void *out, size_t *length) {
    if (!length) { errno = EFAULT; return -1; }
    size_t required = strlen(machine) + 1;
    if (!out) { *length = required; return 0; }
    if (*length < required) {
        memcpy(out, machine, *length);
        errno = ENOMEM;
        return -1;
    }
    memcpy(out, machine, required);
    *length = required;
    return 0;
}

#if defined(__APPLE__) && !defined(LC_MODEL_PREVIEW_ONLY)
#include <sys/types.h>
#include <sys/sysctl.h>
#include <sys/utsname.h>

static const char *lcGuestMachine;

static int LCGuestUname(struct utsname *value) {
    int result = uname(value);
    if (result == 0) {
        memset(value->machine, 0, sizeof(value->machine));
        strlcpy(value->machine, lcGuestMachine, sizeof(value->machine));
    }
    return result;
}

static int LCGuestSysctlByName(const char *name, void *out, size_t *length, void *input, size_t size) {
    if (name && !input && !size && length && strcmp(name, "hw.machine") == 0) {
        return LCReadMachine(lcGuestMachine, out, length);
    }
    return sysctlbyname(name, out, length, input, size);
}

static int LCGuestSysctl(int *key, unsigned int count, void *out, size_t *length, void *input, size_t size) {
    if (key && count == 2 && key[0] == CTL_HW && key[1] == HW_MACHINE && !input && !size && length) {
        return LCReadMachine(lcGuestMachine, out, length);
    }
    return sysctl(key, count, out, length, input, size);
}
#endif
