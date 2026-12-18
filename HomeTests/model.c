// Exercise the same identifier, bundle and buffer logic used by LCBootstrap.
#include "../LiveContainer/LCDeviceModel.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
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
