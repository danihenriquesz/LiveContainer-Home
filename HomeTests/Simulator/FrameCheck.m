// Compile the actual observer inside this test translation unit so its
// private link table never needs to be exposed in the device build.
#import "FrameCheck.h"
#import "LCFramePacing.m"

bool LCCheckFrameLinks(void) {
    if (@available(iOS 18.0, *)) {
        LCFramePacing *observer = [LCFramePacing new];
        UIWindow *a = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 100, 100)];
        UIWindow *b = [[UIWindow alloc] initWithFrame:a.bounds];
        // Supply synthetic caps solely to exercise the UIKit branch on a
        // 60 Hz simulator. Neither window is presented. No frequency measured.
        [observer applyPeak:120 to:a];
        [observer applyPeak:120 to:b];
        UIUpdateLink *link = [observer.links objectForKey:a];
        UIUpdateLink *other = [observer.links objectForKey:b];
        if (!link.enabled || !other.enabled || link.requiresContinuousUpdates || link == other) return false;
        if (link.preferredFrameRateRange.preferred != 120) return false;
        [observer applyPeak:80 to:a];
        if ([observer.links objectForKey:a] != link || link.preferredFrameRateRange.preferred != 80) return false;
        [observer changed:[NSNotification notificationWithName:UIWindowDidBecomeHiddenNotification object:a]];
        if (link.enabled || !other.enabled || [observer.links objectForKey:a]) return false;
        [observer applyPeak:0 to:b];
        return !other.enabled && observer.links.count == 0;
    }
    return true;
}
