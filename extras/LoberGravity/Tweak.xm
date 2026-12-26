#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "GravityManager.h"

@interface SBIconListView : UIView
- (void)layoutIconsNow;
@end

@interface SBHomeScreenWindow : UIWindow
@end

%group LoberGravityHooks

%hook SBIconListView

- (void)layoutIconsNow {
    %orig;
    [[LGGravityManager sharedManager] registerListView:self];
}

- (void)willMoveToWindow:(UIWindow *)window {
    if (window == nil) {
        [[LGGravityManager sharedManager] unregisterListView:self];
    }
    %orig;
}

%end

%hook SBHomeScreenWindow

- (void)motionEnded:(UIEventSubtype)motion withEvent:(UIEvent *)event {
    %orig;
    if (motion == UIEventSubtypeMotionShake && self.isKeyWindow) {
        [[LGGravityManager sharedManager] toggleGravity];
    }
}

%end
%end

%ctor {
    @autoreleasepool {
        Class listClass = objc_getClass("SBIconListView");
        Class homeWindowClass = objc_getClass("SBHomeScreenWindow");

        // Do not install hooks unless both expected runtime entry points exist.
        // This is a conservative compatibility check, not proof of iOS 27 support.
        BOOL hasLayoutHook = listClass &&
            class_getInstanceMethod(listClass, @selector(layoutIconsNow)) != NULL;
        BOOL hasShakeHook = homeWindowClass &&
            class_getInstanceMethod(homeWindowClass, @selector(motionEnded:withEvent:)) != NULL;

        if (!hasLayoutHook || !hasShakeHook) {
            NSLog(@"[LoberGravity] Required SpringBoard methods were not found; tweak stays inactive.");
            return;
        }

        %init(LoberGravityHooks);
        NSLog(@"[LoberGravity] Hooks installed; shake on the Home Screen to toggle gravity.");
    }
}
