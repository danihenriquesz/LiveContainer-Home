// LiveContainer Home • 2026-12-24
// The launcher and each LiveProcess run the same bootstrap. Install once
// per process, before UIKit makes its windows visible. No guest bundle edits.
#import "LCFramePacing.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 180000 && !TARGET_OS_MACCATALYST

// The SwiftUI framework and the host are separate targets. A signal names
// only the window whose launcher moved. No touch data or guest gestures.
static NSNotificationName const LCHomeMotion = @"LCHomeInteractiveMotion";

API_AVAILABLE(ios(18.0))
@interface LCWindowPacing : NSObject
@property(nonatomic, strong) UIUpdateLink *link;
@property(nonatomic) int peak;
@property(nonatomic) CFTimeInterval until;
- (void)configure:(int)peak;
- (void)motionAt:(CFTimeInterval)now;
- (void)expireAt:(CFTimeInterval)now;
- (void)stop;
@end

@implementation LCWindowPacing
- (void)configure:(int)peak {
    if (_peak != peak) {
        _peak = peak;
        _link.preferredFrameRateRange = CAFrameRateRangeMake(_until > 0 ? peak : 60, peak, peak);
    }
    if (!_link.enabled) _link.enabled = YES;
}

- (void)motionAt:(CFTimeInterval)now {
    if (!_link.enabled || !_peak) return;
    // Cover the native deceleration even after a short flick. A subsequent
    // gesture extends the same deadline without scheduling another timer.
    BOOL starting = _until == 0;
    _until = now + 0.60;
    if (starting) {
        _link.preferredFrameRateRange = CAFrameRateRangeMake(_peak, _peak, _peak);
        _link.requiresContinuousUpdates = YES;
    }
}

- (void)expireAt:(CFTimeInterval)now {
    if (_until == 0 || now < _until) return;
    _until = 0;
    _link.requiresContinuousUpdates = NO;
    _link.preferredFrameRateRange = CAFrameRateRangeMake(60, _peak, _peak);
}

- (void)stop {
    _until = 0;
    _link.enabled = NO;
    _link.requiresContinuousUpdates = NO;
}
@end

API_AVAILABLE(ios(18.0))
@interface LCFramePacing : NSObject
@property(nonatomic, strong) NSHashTable<UIWindow *> *windows;
@property(nonatomic, strong) NSMapTable<UIWindow *, LCWindowPacing *> *links;
@property(nonatomic) BOOL suspended;
- (void)applyPeak:(int)peak to:(UIWindow *)window;
@end

@implementation LCFramePacing

- (instancetype)init {
    if ((self = [super init])) {
        _windows = NSHashTable.weakObjectsHashTable;
        _links = NSMapTable.weakToStrongObjectsMapTable;
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        [center addObserver:self selector:@selector(launcherMoved:) name:LCHomeMotion object:nil];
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

- (void)launcherMoved:(NSNotification *)note {
    // Look up an existing eligible link only. Motion cannot override a
    // suspension, Low Power Mode, a thermal limit or a 60 Hz display.
    if (!NSThread.isMainThread || ![note.object isKindOfClass:UIWindow.class]) return;
    [[self.links objectForKey:note.object] motionAt:CACurrentMediaTime()];
}

- (void)stop:(UIWindow *)window {
    [[self.links objectForKey:window] stop];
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
    LCWindowPacing *state = [self.links objectForKey:window];
    if (!state) {
        state = [LCWindowPacing new];
        UIUpdateLink *link;
        // A UIWindow is the root of its hierarchy. Bind to the scene
        // directly, including when a guest replaces its root controller.
        // Legacy windows without scenes use an attached content view.
        // Attach an action before enabling. The weak capture also covers
        // removal without a hide notification. Never drive a redraw here.
        __weak UIWindow *owner = window;
        __weak LCWindowPacing *weakState = state;
        void (^action)(UIUpdateLink *, UIUpdateInfo *) = ^(UIUpdateLink *current, UIUpdateInfo *info) {
            LCWindowPacing *session = weakState;
            if (!owner || !session) {
                current.enabled = NO;
            } else if (session.until > 0) {
                [session expireAt:CACurrentMediaTime()];
            }
        };
        if (window.windowScene) {
            link = [UIUpdateLink updateLinkForWindowScene:window.windowScene actionHandler:action];
        } else {
            UIView *content = window.rootViewController.viewIfLoaded;
            if (content.window != window) return;
            link = [UIUpdateLink updateLinkForView:content actionHandler:action];
        }
        if (!link) return;
        link.requiresContinuousUpdates = NO;
        state.link = link;
        [self.links setObject:state forKey:window];
    }
    [state configure:peak];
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
