// LiveContainer Home • 2026-12-23
#pragma once
#include <stdbool.h>

// A zero result means leave the entire decision to UIKit.
static inline int LCPreferredRefresh(int maximum, bool active, bool lowPower, bool hot) {
    if (!active || lowPower || hot || maximum <= 60) return 0;
    return maximum < 120 ? maximum : 120;
}

void LCObserveFramePacing(void);
