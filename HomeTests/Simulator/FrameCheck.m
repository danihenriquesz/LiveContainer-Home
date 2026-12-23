// Compile the actual observer inside this test translation unit so its
// private link table never needs to be exposed in the device build.
#import "FrameCheck.h"
#define LC_FRAME_CHECK(step) NSLog(@"FrameCheck %s", step)
#import "LCFramePacing.m"

static NSString *CheckVisibleWindows(UIWindowScene *scene) {
    if (@available(iOS 18.0, *)) {
        NSLog(@"FrameCheck creating test windows");
        LCFramePacing *observer = [LCFramePacing new];
        UIWindow *a = [[UIWindow alloc] initWithWindowScene:scene];
        UIWindow *b = [[UIWindow alloc] initWithWindowScene:scene];
        // These transparent, non-key windows are attached to a live scene,
        // below the app. Supply synthetic caps to exercise the UIKit branch
        // on a 60 Hz simulator. This does not measure the display frequency.
        for (UIWindow *window in @[a, b]) {
            window.windowLevel = UIWindowLevelNormal - 1;
            window.rootViewController = [UIViewController new];
            window.userInteractionEnabled = NO;
            window.hidden = NO;
        }
        NSLog(@"FrameCheck [observer applyPeak:120 to:a];");
        [observer applyPeak:120 to:a];
        NSLog(@"FrameCheck [observer applyPeak:120 to:b];");
        [observer applyPeak:120 to:b];
        UIUpdateLink *link = [observer.links objectForKey:a];
        UIUpdateLink *other = [observer.links objectForKey:b];
        if (!link.enabled || !other.enabled || link.requiresContinuousUpdates || link == other)
            return @"Expected two independent, non-continuous UIKit links";
        if (link.preferredFrameRateRange.preferred != 120)
            return [NSString stringWithFormat:@"Initial preference was %g", link.preferredFrameRateRange.preferred];
        NSLog(@"FrameCheck [observer applyPeak:80 to:a];");
        [observer applyPeak:80 to:a];
        if ([observer.links objectForKey:a] != link || link.preferredFrameRateRange.preferred != 80)
            return [NSString stringWithFormat:@"Reconfigured preference was %g", link.preferredFrameRateRange.preferred];
        NSLog(@"FrameCheck a.hidden = YES;");
        a.hidden = YES;
        if (link.enabled || !other.enabled || [observer.links objectForKey:a])
            return @"Hiding the first window did not stop its own UIUpdateLink independently";
        NSLog(@"FrameCheck [observer applyPeak:0 to:b];");
        [observer applyPeak:0 to:b];
        b.hidden = YES;
        if (other.enabled || observer.links.count) return @"Retained an active link after suspension";
        NSLog(@"FrameCheck return @OK;");
        return @"OK";
    }
    return @"The test requires iOS 18 or later";
}

NSString *LCCheckFrameLinks(UIWindowScene *scene) {
    @try {
        return CheckVisibleWindows(scene);
    } @catch (NSException *exception) {
        NSLog(@"FrameCheck %@ %@", exception.name, exception.reason);
        return exception.reason ?: exception.name;
    }
}
