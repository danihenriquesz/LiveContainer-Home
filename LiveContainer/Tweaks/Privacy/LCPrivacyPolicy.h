// Portable policy shared by the device implementation and the regression suite.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

enum { LCGroupCount = 128, LCControlGroup = 0 };
typedef enum { LCSlotUnavailable, LCSlotOccupied, LCSlotEmpty } LCSlotState;
typedef LCSlotState (*LCProbeSlot)(unsigned slot, void *context);

// Slot zero holds ownership records. Only a verified empty group may be
// assigned. Previously populated 1.1.2 groups have no provable unique owner.
static inline int LCFindFreeGroup(const bool reserved[LCGroupCount], LCProbeSlot probe, void *context) {
    for (unsigned slot = 1; slot < LCGroupCount; ++slot) {
        if (!reserved[slot] && probe(slot, context) == LCSlotEmpty) return (int)slot;
    }
    return -1;
}

static inline bool LCValidGroup(long long slot) {
    return slot > LCControlGroup && slot < LCGroupCount;
}

static inline bool LCValidComponent(const char *text, size_t byteCount) {
    return text && byteCount > 0 && byteCount <= 255 && !memchr(text, 0, byteCount) &&
           !memchr(text, '/', byteCount) && !memchr(text, '\\', byteCount) &&
           !(byteCount == 1 && text[0] == '.') && !(byteCount == 2 && !memcmp(text, "..", 2));
}

// App Group identifiers are a single literal DNS-like component, never a path.
static inline bool LCValidGroupName(const char *name, size_t n) {
    if (!LCValidComponent(name, n) || name[0] == '.' || name[n-1] == '.') return false;
    for (size_t i = 0; i < n; ++i) {
        unsigned char c = name[i];
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
            (c >= '0' && c <= '9') || c == '-' || c == '_') continue;
        if (c != '.' || (i && name[i-1] == '.')) return false;
    }
    return true;
}
