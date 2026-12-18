// Exercise production C decisions and directory operations, including real
// descriptor locks and symlinks. No Apple runtime or user data is needed.
#include "../../LiveContainer/Tweaks/Privacy/LCFileIsolation.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>

typedef struct {
    LCSlotState state[LCGroupCount];
    unsigned calls[LCGroupCount];
} Mock;

static LCSlotState probe(unsigned slot, void *ctx) {
    Mock *mock = ctx;
    assert(slot > 0 && slot < LCGroupCount);
    ++mock->calls[slot];
    return mock->state[slot];
}

static void groups(void) {
    bool reserved[LCGroupCount] = {false};
    Mock m = {0};
    assert(!LCValidGroup(-1) && !LCValidGroup(0) && !LCValidGroup(128));
    assert(LCValidGroup(1) && LCValidGroup(127));
    assert(LCFindFreeGroup(reserved, probe, &m) == -1);
    m.state[1] = LCSlotOccupied;
    m.state[2] = LCSlotUnavailable;
    m.state[3] = LCSlotEmpty;
    m.state[5] = LCSlotEmpty;
    for (int app = 0; app < 2; ++app) {
        int selected = LCFindFreeGroup(reserved, probe, &m);
        assert(selected == (app ? 5 : 3));
        reserved[selected] = true;
    }
    assert(LCFindFreeGroup(reserved, probe, &m) == -1);
    assert(m.calls[0] == 0 && m.calls[3] == 2);
    memset(&m, 0, sizeof(m));
    memset(reserved, 0, sizeof(reserved));
    for (int i = 1; i < LCGroupCount; ++i) m.state[i] = LCSlotEmpty;
    for (int i = 1; i < LCGroupCount; ++i) {
        int freeSlot = LCFindFreeGroup(reserved, probe, &m);
        assert(freeSlot == i);
        reserved[freeSlot] = true;
    }
    assert(LCFindFreeGroup(reserved, probe, &m) == -1);
    puts("OK: 127 unique slots, occupied and unavailable groups, exhaustion, control group excluded");
}

int main(void) {
    groups();
    const char *bad[] = {"", ".", "..", "../B", "a/b", "group..test", ".app", "com.other.", "a\\b", "A%2fB"};
    for (size_t i = 0; i < sizeof(bad)/sizeof(*bad); ++i)
        assert(!LCValidGroupName(bad[i], strlen(bad[i])));
    assert(LCValidGroupName("group.example.App-1", strlen("group.example.App-1")));
    assert(!LCValidComponent("a\0b",3));
    char template[] = "/tmp/lc-privacy-XXXXXX";
    char *tmp = mkdtemp(template);
    assert(tmp);
    int root = LCOpenRoot(tmp);
    int a = LCOpenDirectoryAt(root, "A");
    int b = LCOpenDirectoryAt(root, "B");
    assert(a >= 0 && b >= 0);
    assert(LCOpenDirectoryAt(a,"..") < 0);
    assert(symlinkat("../B",a,"tmp") == 0);
    assert(LCOpenDirectoryAt(a,"tmp") < 0);
    assert(unlinkat(a,"tmp",0) == 0);
    int child = LCOpenDirectoryAt(a,"tmp");
    assert(child >= 0);
    close(child);
    assert(faccessat(b,"tmp",F_OK,0) < 0);
    int fd = LCLockDirectory(root, "Profile.lock", LOCK_EX);
    assert(fd >= 0);
    pid_t pid = fork();
    assert(pid >= 0);
    if (!pid) {
        close(fd);
        int competing = LCLockDirectory(root, "Profile.lock", LOCK_EX);
        _exit(competing < 0 ? 0 : 1);
    }
    int status;
    assert(waitpid(pid, &status, 0) == pid && WIFEXITED(status) && WEXITSTATUS(status) == 0);
    close(fd);
    fd = LCLockDirectory(root, "Profile.lock", LOCK_EX);
    assert(fd >= 0);
    close(fd);
    assert(unlinkat(root,"Profile.lock",0) == 0);
    assert(unlinkat(a,"tmp",AT_REMOVEDIR) == 0);
    close(a); close(b);
    assert(unlinkat(root,"A",AT_REMOVEDIR) == 0 && unlinkat(root,"B",AT_REMOVEDIR) == 0);
    close(root);
    assert(rmdir(tmp) == 0);
    puts("OK: path validation, symlink refusal, separate roots, competing writer and lock reacquisition");
}
