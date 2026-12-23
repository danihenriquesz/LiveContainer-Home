// Compile the actual observer inside this test translation unit so its
// private link table never needs to be exposed in the device build.
#import "FrameCheck.h"
#import "LCFramePacing.m"

// Supply synthetic caps to exercise the UIKit branch on a 60 Hz
// simulator. This checks preferences, not screen refresh frequency.
NSString *LCCheckFrameLinks(UIWindow *a, UIWindow *b) {
    if (@available(iOS 18.0, *)) {
        if (!a.windowScene || !b.windowScene || a.hidden || b.hidden)
            return @"Expected two visible windows";
        LCFramePacing *observer = [LCFramePacing new];
        [observer applyPeak:120 to:a];
        [observer applyPeak:120 to:b];
        UIUpdateLink *link = [observer.links objectForKey:a];
        UIUpdateLink *other = [observer.links objectForKey:b];
        if (!link.enabled || !other.enabled || link.requiresContinuousUpdates || link == other)
            return @"Expected two independent, non-continuous UIKit links";
        if (link.preferredFrameRateRange.preferred != 120)
            return [NSString stringWithFormat:@"Initial preference was %g", link.preferredFrameRateRange.preferred];
        [observer applyPeak:80 to:a];
        if ([observer.links objectForKey:a] != link || link.preferredFrameRateRange.preferred != 80)
            return [NSString stringWithFormat:@"Reconfigured preference was %g", link.preferredFrameRateRange.preferred];
        a.hidden = YES;
        if (link.enabled || !other.enabled || [observer.links objectForKey:a])
            return @"Hiding the first window did not stop its own UIUpdateLink independently";
        [observer applyPeak:0 to:b];
        b.hidden = YES;
        if (other.enabled || observer.links.count) return @"Retained an active link after suspension";
        return @"OK";
    }
    return @"The test requires iOS 18 or later";
}
