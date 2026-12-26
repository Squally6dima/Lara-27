#import "GravityManager.h"
#import <CoreMotion/CoreMotion.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

@interface LGIconState : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, assign) CGPoint baseCenter;
@property (nonatomic, assign) CGPoint offset;
@property (nonatomic, assign) CGPoint velocity;
@property (nonatomic, assign) CGSize size;
@property (nonatomic, assign) CGAffineTransform baseTransform;
@end

@implementation LGIconState
@end

@interface LGPageState : NSObject
@property (nonatomic, weak) UIView *listView;
@property (nonatomic, strong) NSMutableArray<LGIconState *> *icons;
@end

@implementation LGPageState
- (instancetype)init {
    self = [super init];
    if (self) {
        _icons = [NSMutableArray array];
    }
    return self;
}
@end

@interface LGGravityManager ()
@property (nonatomic, strong) CMMotionManager *motionManager;
@property (nonatomic, strong) NSMapTable<UIView *, LGPageState *> *pages;
@property (nonatomic, assign, getter=isActive) BOOL active;
@property (nonatomic, assign) CFTimeInterval lastTick;
@end

@implementation LGGravityManager

+ (instancetype)sharedManager {
    static LGGravityManager *manager;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [LGGravityManager new];
    });
    return manager;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _motionManager = [CMMotionManager new];
        _pages = [NSMapTable weakToStrongObjectsMapTable];
    }
    return self;
}

- (void)onMain:(dispatch_block_t)block {
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

- (void)registerListView:(UIView *)listView {
    if (!listView) return;

    __weak typeof(self) weakSelf = self;
    [self onMain:^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        LGPageState *page = [self.pages objectForKey:listView];
        if (!page) {
            page = [LGPageState new];
            page.listView = listView;
            [self.pages setObject:page forKey:listView];
        }

        if (self.isActive) {
            [self captureIconsForPage:page];
        }
    }];
}

- (void)unregisterListView:(UIView *)listView {
    if (!listView) return;

    __weak typeof(self) weakSelf = self;
    [self onMain:^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        LGPageState *page = [self.pages objectForKey:listView];
        if (!page) return;

        [self restorePage:page animated:NO];
        [self.pages removeObjectForKey:listView];
    }];
}

- (void)captureIconsForPage:(LGPageState *)page {
    UIView *listView = page.listView;
    if (!listView) return;

    // Keep existing states so repeated SpringBoard layout passes do not
    // reset an icon while the effect is active.
    NSHashTable<UIView *> *knownViews = [NSHashTable weakObjectsHashTable];
    for (LGIconState *state in page.icons) {
        if (state.view) [knownViews addObject:state.view];
    }

    for (UIView *candidate in listView.subviews) {
        NSString *className = [NSStringFromClass(candidate.class) lowercaseString];
        if (![className containsString:@"iconview"]) continue;
        if (candidate.bounds.size.width < 24.0 || candidate.bounds.size.height < 24.0) continue;
        if ([knownViews containsObject:candidate]) continue;

        LGIconState *state = [LGIconState new];
        state.view = candidate;
        state.baseCenter = candidate.center;
        state.size = candidate.bounds.size;
        state.baseTransform = candidate.transform;
        state.offset = CGPointZero;
        state.velocity = CGPointZero;
        [page.icons addObject:state];
    }
}

- (void)toggleGravity {
    __weak typeof(self) weakSelf = self;
    [self onMain:^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        if (self.isActive) {
            [self stopGravity];
        } else {
            [self startGravity];
        }
    }];
}

- (void)startGravity {
    if (!self.motionManager.isDeviceMotionAvailable) {
        NSLog(@"[LoberGravity] Device motion is unavailable.");
        return;
    }

    for (LGPageState *page in self.pages.objectEnumerator) {
        [self captureIconsForPage:page];
    }

    BOOL hasIcons = NO;
    for (LGPageState *page in self.pages.objectEnumerator) {
        if (page.icons.count > 0) {
            hasIcons = YES;
            break;
        }
    }

    if (!hasIcons) {
        NSLog(@"[LoberGravity] No Home Screen icon views are registered yet.");
        return;
    }

    self.active = YES;
    self.lastTick = CACurrentMediaTime();
    self.motionManager.deviceMotionUpdateInterval = 1.0 / 60.0;

    __weak typeof(self) weakSelf = self;
    [self.motionManager startDeviceMotionUpdatesUsingReferenceFrame:CMAttitudeReferenceFrameXArbitraryZVertical
                                                              toQueue:[NSOperationQueue mainQueue]
                                                          withHandler:^(CMDeviceMotion *motion, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !self.isActive) return;

        if (error || !motion) {
            NSLog(@"[LoberGravity] Motion update failed; restoring icons.");
            [self stopGravity];
            return;
        }

        CFTimeInterval now = CACurrentMediaTime();
        NSTimeInterval dt = now - self.lastTick;
        self.lastTick = now;
        if (dt <= 0.0 || dt > 0.20) dt = 1.0 / 60.0;

        [self stepWithGravity:motion.gravity deltaTime:dt];
    }];

    NSLog(@"[LoberGravity] Gravity enabled. Shake again to restore icons.");
}

- (void)stepWithGravity:(CMAcceleration)gravity deltaTime:(NSTimeInterval)dt {
    const CGFloat acceleration = 1050.0;
    const CGFloat bounce = 0.42;
    const CGFloat friction = pow(0.985, dt * 60.0);
    const CGFloat maxSpeed = 2600.0;

    for (LGPageState *page in self.pages.objectEnumerator) {
        UIView *listView = page.listView;
        if (!listView.window) continue;

        CGRect bounds = listView.bounds;
        for (LGIconState *state in page.icons) {
            UIView *view = state.view;
            if (!view || view.superview != listView) continue;

            CGPoint velocity = state.velocity;
            CGPoint offset = state.offset;

            velocity.x += gravity.x * acceleration * dt;
            // Core Motion reports gravity in device coordinates; invert Y
            // to make the visible effect follow the screen's vertical axis.
            velocity.y += -gravity.y * acceleration * dt;

            velocity.x *= friction;
            velocity.y *= friction;

            CGFloat speed = hypot(velocity.x, velocity.y);
            if (speed > maxSpeed) {
                CGFloat factor = maxSpeed / speed;
                velocity.x *= factor;
                velocity.y *= factor;
            }

            offset.x += velocity.x * dt;
            offset.y += velocity.y * dt;

            CGFloat halfWidth = state.size.width * 0.5;
            CGFloat halfHeight = state.size.height * 0.5;
            CGFloat minX = CGRectGetMinX(bounds) + halfWidth - state.baseCenter.x;
            CGFloat maxX = CGRectGetMaxX(bounds) - halfWidth - state.baseCenter.x;
            CGFloat minY = CGRectGetMinY(bounds) + halfHeight - state.baseCenter.y;
            CGFloat maxY = CGRectGetMaxY(bounds) - halfHeight - state.baseCenter.y;

            if (offset.x < minX) {
                offset.x = minX;
                velocity.x = fabs(velocity.x) * bounce;
            } else if (offset.x > maxX) {
                offset.x = maxX;
                velocity.x = -fabs(velocity.x) * bounce;
            }

            if (offset.y < minY) {
                offset.y = minY;
                velocity.y = fabs(velocity.y) * bounce;
            } else if (offset.y > maxY) {
                offset.y = maxY;
                velocity.y = -fabs(velocity.y) * bounce;
            }

            state.offset = offset;
            state.velocity = velocity;

            CGAffineTransform translation = CGAffineTransformMakeTranslation(offset.x, offset.y);
            view.transform = CGAffineTransformConcat(state.baseTransform, translation);
        }
    }
}

- (void)stopGravity {
    if (!self.isActive) return;

    self.active = NO;
    [self.motionManager stopDeviceMotionUpdates];

    for (LGPageState *page in self.pages.objectEnumerator) {
        [self restorePage:page animated:YES];
    }

    NSLog(@"[LoberGravity] Gravity disabled; icon transforms restored.");
}

- (void)restorePage:(LGPageState *)page animated:(BOOL)animated {
    NSArray<LGIconState *> *states = [page.icons copy];

    void (^restore)(void) = ^{
        for (LGIconState *state in states) {
            UIView *view = state.view;
            if (view) view.transform = state.baseTransform;
            state.offset = CGPointZero;
            state.velocity = CGPointZero;
        }
    };

    if (animated) {
        [UIView animateWithDuration:0.35
                              delay:0
             usingSpringWithDamping:0.82
              initialSpringVelocity:0.25
                            options:UIViewAnimationOptionBeginFromCurrentState |
                                    UIViewAnimationOptionAllowUserInteraction
                         animations:restore
                         completion:nil];
    } else {
        restore();
    }
}

@end
