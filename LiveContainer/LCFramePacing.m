// LiveContainer Home • 2026-12-23
// The launcher and each LiveProcess run the same bootstrap. Install once
// per process, before UIKit makes its windows visible. No guest bundle edits.
#import "LCFramePacing.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 180000 && !TARGET_OS_MACCATALYST

#ifndef LC_FRAME_CHECK
#define LC_FRAME_CHECK(step) ((void)0)
#endif

API_AVAILABLE(ios(18.0))
@interface LCFramePacing : NSObject
@property(nonatomic, strong) NSHashTable<UIWindow *> *windows;
@property(nonatomic, strong) NSMapTable<UIWindow *, UIUpdateLink *> *links;
@property(nonatomic) BOOL suspended;
- (void)applyPeak:(int)peak to:(UIWindow *)window;
@end

@implementation LCFramePacing

- (instancetype)init {
    if ((self = [super init])) {
        _windows = NSHashTable.weakObjectsHashTable;
        _links = NSMapTable.weakToStrongObjectsMapTable;
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        for (NSNotificationName name in @[UIWindowDidBecomeVisibleNotification, UIWindowDidBecomeKeyNotification,
                    UIWindowDidBecomeHiddenNotification, UISceneDidActivateNotification,
                    UISceneWillDeactivateNotification, UISceneDidDisconnectNotification,
                    UIApplicationDidBecomeActiveNotification, UIApplicationWillResignActiveNotification,
                    UIApplicationDidEnterBackgroundNotification, NSProcessInfoPowerStateDidChangeNotification,
                    NSProcessInfoThermalStateDidChangeNotification, UIScreenModeDidChangeNotification]) {
            [center addObserver:self selector:@selector(changed:) name:name object:nil];
        }
    }
    return self;
}

- (void)stop:(UIWindow *)window {
    [self.links objectForKey:window].enabled = NO;
    [self.links removeObjectForKey:window];
}

- (void)refresh:(UIWindow *)window {
    UIWindowScene *scene = window.windowScene;
    BOOL active = !self.suspended && !window.hidden && window.windowLevel == UIWindowLevelNormal &&
                  (!scene || scene.activationState == UISceneActivationStateForegroundActive);
    NSProcessInfo *process = NSProcessInfo.processInfo;
    UIScreen *screen = scene.screen ?: window.screen;
    int peak = LCPreferredRefresh((int)screen.maximumFramesPerSecond, active, process.lowPowerModeEnabled,
                                  process.thermalState >= NSProcessInfoThermalStateSerious);
    [self applyPeak:peak to:window];
}

- (void)applyPeak:(int)peak to:(UIWindow *)window {
    if (!peak) {
        [self stop:window];
        return;
    }
    UIUpdateLink *link = [self.links objectForKey:window];
    if (!link) {
        // A UIWindow is the root of its hierarchy. Bind to the scene
        // directly, including when a guest replaces its root controller.
        // Legacy windows without scenes use an attached content view.
        // Attach an action before enabling. The weak capture also covers
        // removal without a hide notification. Never drive a redraw here.
        __weak UIWindow *owner = window;
        void (^action)(UIUpdateLink *, UIUpdateInfo *) = ^(UIUpdateLink *current, UIUpdateInfo *info) {
            if (!owner) current.enabled = NO;
        };
        LC_FRAME_CHECK("attach");
        if (window.windowScene) {
            link = [UIUpdateLink updateLinkForWindowScene:window.windowScene actionHandler:action];
        } else {
            UIView *content = window.rootViewController.viewIfLoaded;
            if (content.window != window) return;
            link = [UIUpdateLink updateLinkForView:content actionHandler:action];
        }
        if (!link) return;
        // Express a preference only for updates UIKit already produces.
        LC_FRAME_CHECK("non-continuous");
        link.requiresContinuousUpdates = NO;
        LC_FRAME_CHECK("retain");
        [self.links setObject:link forKey:window];
    }
    LC_FRAME_CHECK("range");
    link.preferredFrameRateRange = CAFrameRateRangeMake(60, peak, peak);
    LC_FRAME_CHECK("enable");
    if (!link.enabled) link.enabled = YES;
    LC_FRAME_CHECK("active");
}

- (void)changed:(NSNotification *)note {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self changed:note]; });
        return;
    }
    NSNotificationName name = note.name;
    if ([note.object isKindOfClass:UIWindow.class]) {
        UIWindow *window = note.object;
        if ([name isEqual:UIWindowDidBecomeHiddenNotification]) {
            [self stop:window];
            [self.windows removeObject:window];
        } else {
            [self.windows addObject:window];
            [self refresh:window];
        }
        return;
    }
    if ([name isEqual:UIApplicationDidEnterBackgroundNotification] ||
        [name isEqual:UIApplicationWillResignActiveNotification]) self.suspended = YES;
    if ([name isEqual:UIApplicationDidBecomeActiveNotification] ||
        [name isEqual:UISceneDidActivateNotification]) self.suspended = NO;
    // A multiwindow app can have a foreground scene while another disconnects.
    BOOL leaving = [name isEqual:UISceneWillDeactivateNotification] || [name isEqual:UISceneDidDisconnectNotification];
    for (UIWindow *window in self.windows.allObjects) {
        if (leaving && window.windowScene == note.object) {
            [self stop:window];
            if ([name isEqual:UISceneDidDisconnectNotification]) [self.windows removeObject:window];
        } else if (!leaving) {
            [self refresh:window];
        }
    }
}
@end
#endif

void LCObserveFramePacing(void) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 180000 && !TARGET_OS_MACCATALYST
    if (@available(iOS 18.0, *)) {
        static LCFramePacing *observer;
        static dispatch_once_t once;
        dispatch_once(&once, ^{ observer = [LCFramePacing new]; });
    }
#endif
}
