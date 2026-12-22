#include <assert.h>
#include <stdio.h>
#include "../LiveContainerSwiftUI/MultitaskSupport/LCGuestSession.h"

int main(void) {
    bool unregister = true;
    LCGuestSession guest = {0};
    assert(LCGuestStart(&guest));
    assert(!LCGuestStart(&guest));
    assert(guest.phase == LCGuestLive);
    assert(LCGuestRequestClose(&guest) && !LCGuestRequestClose(&guest));
    assert(LCGuestFinish(&guest, &unregister) && unregister);
    assert(!LCGuestFinish(&guest, &unregister) && !unregister);
    assert(!LCGuestStart(&guest) && !LCGuestRequestClose(&guest));

    LCGuestSession failed = {0};
    assert(LCGuestFinish(&failed, &unregister) && !unregister);
    assert(!LCGuestStart(&failed));
    LCGuestSession early = {0};
    assert(!LCGuestRequestClose(&early));
    assert(LCGuestStart(&early) && early.phase == LCGuestClosing);
    assert(LCGuestFinish(&early, &unregister) && unregister);
    LCGuestSession interrupted = {0};
    assert(LCGuestStart(&interrupted));
    assert(LCGuestFinish(&interrupted, &unregister) && unregister);
    assert(!LCGuestRequestClose(&interrupted));
    puts("OK: extension request ownership, cancellation, close during startup, stale callbacks");
}
