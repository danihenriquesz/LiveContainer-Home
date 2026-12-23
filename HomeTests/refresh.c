#include <assert.h>
#include <stdio.h>
#include "../LiveContainer/LCFramePacing.h"

int main(void) {
    for (int maximum = 0; maximum <= 240; maximum++) {
        for (unsigned flags = 0; flags < 8; flags++) {
            int peak = LCPreferredRefresh(maximum, flags & 1, flags & 2, flags & 4);
            if (flags != 1 || maximum <= 60) assert(peak == 0);
            else assert(peak == (maximum > 120 ? 120 : maximum));
        }
    }
    puts("OK: 1928 combinations of refresh cap, visibility, power and thermal state");
}
