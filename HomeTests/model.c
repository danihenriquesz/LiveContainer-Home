// Exercise the same identifier, bundle and buffer logic used by LCBootstrap.
#include "../LiveContainer/LCDeviceModel.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    const char *const profiles[] = {
        "iPhone19,7", "iPhone19,3", "iPhone19,2", "iPhone19,4", "iPhone18,2",
        "iPhone18,1", "iPhone18,3", "iPhone18,4", "iPhone18,5", "iPhone17,2",
        "iPhone17,1", "iPhone17,4", "iPhone17,3", "iPhone17,5", "iPhone16,2",
        "iPhone16,1", "iPhone15,5", "iPhone15,4", "iPhone15,3", "iPhone15,2",
        "iPhone14,8", "iPhone14,7", "iPhone14,3", "iPhone14,2", "iPhone14,5",
        "iPhone14,4", "iPhone14,6"
    };
    for (size_t idx = 0; idx < sizeof(profiles)/sizeof(profiles[0]); ++idx) {
        const char *machine = LCSelectedMachine(profiles[idx]);
        assert(machine && strcmp(machine, profiles[idx]) == 0);
        char buffer[64] = {0};
        size_t length = 0;
        assert(LCReadMachine(machine, NULL, &length) == 0);
        assert(length == strlen(machine) + 1 && length <= sizeof(buffer));
        assert(LCReadMachine(machine, buffer, &length) == 0 && !strcmp(machine, buffer));
#ifdef __APPLE__
        struct utsname output;
        lcGuestMachine = machine;
        assert(LCGuestUname(&output) == 0 && !strcmp(output.machine, machine));
        memset(buffer, 0, sizeof(buffer));
        assert(LCGuestSysctlByName("hw.machine", buffer, &length, NULL, 0) == 0 && !strcmp(buffer, machine));
        int query[] = {CTL_HW, HW_MACHINE};
        memset(buffer, 0, sizeof(buffer));
        assert(LCGuestSysctl(query, 2, buffer, &length, NULL, 0) == 0 && !strcmp(buffer, machine));
#endif
    }
    puts("OK: 27 local model profiles");
    const char *machine = LCSelectedMachine("iPhone19,7");
    assert(machine && strcmp(machine, "iPhone19,7") == 0);
    assert(!LCSelectedMachine(NULL) && !LCSelectedMachine("") && !LCSelectedMachine("iPhone00,0"));
    assert(!LCSelectedMachine("iPhone19,7/other"));
    assert(LCImageInGuest("/var/App/A.app", "/private/var/App/A.app/A"));
    assert(LCImageInGuest("/private/var/App/A.app", "/var/App/A.app/Frameworks/F.framework/F"));
    assert(!LCImageInGuest("/var/App/A.app", "/var/App/A.app.bak/A"));
    assert(!LCImageInGuest("/var/App/A.app", "/var/App/A.app/../B.app/B"));
    assert(!LCImageInGuest("/var/App/A.app", "/var/App/B.app/B"));
    assert(!LCImageInGuest("/var/App/A.app", "/System/Library/UIKit"));
    assert(!LCImageInGuest("/var/App/A.app", NULL));
    assert(!LCImageInGuest("/", "/var/App/A.app/A"));
    assert(!LCImageInGuest("/var/App/A.app", "/var/App/A.app"));
    size_t count = 0;
    assert(LCReadMachine(machine, NULL, &count) == 0 && count == strlen(machine) + 1);
    char out[64];
    for (size_t n = 0; n < sizeof(out); n++) {
        memset(out, 'X', sizeof(out));
        size_t length = n;
        int result = LCReadMachine(machine, out, &length);
        if (n < count) {
            assert(result == -1 && errno == ENOMEM && length == n);
            assert(memcmp(out, machine, n) == 0 && out[n] == 'X');
        } else {
            assert(result == 0 && length == count && strcmp(out, machine) == 0);
            assert(out[count] == 'X');
        }
    }
    assert(LCReadMachine(machine, out, NULL) == -1 && errno == EFAULT);
#ifdef __APPLE__
    lcGuestMachine = machine;
    struct utsname actual, guest;
    assert(uname(&actual) == 0 && LCGuestUname(&guest) == 0);
    assert(strcmp(guest.machine, machine) == 0);
    assert(strcmp(guest.release, actual.release) == 0 && strcmp(guest.sysname, actual.sysname) == 0);
    size_t size = 0;
    assert(LCGuestSysctlByName("hw.machine", NULL, &size, NULL, 0) == 0 && size == count);
    assert(LCGuestSysctlByName("hw.machine", out, &size, NULL, 0) == 0 && !strcmp(out, machine));
    int key[] = {CTL_HW, HW_MACHINE};
    memset(out, 0, sizeof(out));
    size = sizeof(out);
    assert(LCGuestSysctl(key, 2, out, &size, NULL, 0) == 0 && size == count && !strcmp(out, machine));
    int cpu = 0, baseline = 0;
    size = sizeof(cpu);
    assert(LCGuestSysctlByName("hw.ncpu", &cpu, &size, NULL, 0) == 0);
    assert(sysctlbyname("hw.ncpu", &baseline, &size, NULL, 0) == 0 && cpu == baseline);
    key[1] = HW_NCPU;
    cpu = 0;
    assert(LCGuestSysctl(key, 2, &cpu, &size, NULL, 0) == 0 && cpu == baseline);
    puts("OK: Darwin model queries and pass-through of unrelated properties");
#endif
    puts("OK: guest model allowlist, isolation and 64 output buffer sizes");
    return 0;
}
