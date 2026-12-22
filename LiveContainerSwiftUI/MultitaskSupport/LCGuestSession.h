// The extension request owns the guest. Host window transitions (including
// temporary disconnection) do not imply that a request has ended.
#pragma once
#include <stdbool.h>

typedef enum {
    LCGuestStarting = 0, LCGuestLive, LCGuestClosing, LCGuestFinished
} LCGuestPhase;

typedef struct {
    LCGuestPhase phase;
    bool registered;
} LCGuestSession;

static inline bool LCGuestStart(LCGuestSession *guest) {
    if (guest->registered || guest->phase == LCGuestFinished) return false;
    guest->registered = true;
    if (guest->phase != LCGuestClosing) guest->phase = LCGuestLive;
    return true;
}

static inline bool LCGuestRequestClose(LCGuestSession *guest) {
    if (guest->phase == LCGuestFinished || guest->phase == LCGuestClosing) return false;
    guest->phase = LCGuestClosing;
    return guest->registered; // If still starting, send the close when the request arrives.
}

static inline bool LCGuestFinish(LCGuestSession *guest, bool *unregister) {
    *unregister = guest->registered;
    guest->registered = false;
    if (guest->phase == LCGuestFinished) return false;
    guest->phase = LCGuestFinished;
    return true;
}
