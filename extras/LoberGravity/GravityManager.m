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
- (void)constrainState:(LGIconState *)state toBounds:(CGRect)bounds restitution:(CGFloat)restitution;
- (void)resolveCollisionsForPage:(LGPageState *)page;
- (void)applicationWillResignActive:(NSNotification *)notification;
- (void)applicationWillTerminate:(NSNotification *)notification;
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

        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self
                   selector:@selector(applicationWillResignActive:)
                       name:UIApplicationWillResignActiveNotification
                     object:nil];
        [center addObserver:self
                   selector:@selector(applicationWillTerminate:)
                       name:UIApplicationWillTerminateNotification
                     object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self.motionManager stopDeviceMotionUpdates];
}

- (void)onMain:(dispatch_block_t)block {
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

- (void)applicationWillResignActive:(NSNotification *)notification {
    if (self.isActive) {
        [self stopGravity];
    }
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [self shutdown];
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

    for (NSInteger index = (NSInteger)page.icons.count - 1; index >= 0; index--) {
        UIView *view = page.icons[(NSUInteger)index].view;
        if (!view || view.superview != listView) {
            [page.icons removeObjectAtIndex:(NSUInteger)index];
        }
    }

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

- (void)constrainState:(LGIconState *)state toBounds:(CGRect)bounds restitution:(CGFloat)restitution {
    CGFloat halfWidth = state.size.width * 0.5;
    CGFloat halfHeight = state.size.height * 0.5;

    CGFloat minX = CGRectGetMinX(bounds) + halfWidth - state.baseCenter.x;
    CGFloat maxX = CGRectGetMaxX(bounds) - halfWidth - state.baseCenter.x;
    CGFloat minY = CGRectGetMinY(bounds) + halfHeight - state.baseCenter.y;
    CGFloat maxY = CGRectGetMaxY(bounds) - halfHeight - state.baseCenter.y;

    if (minX > maxX) minX = maxX = CGRectGetMidX(bounds) - state.baseCenter.x;
    if (minY > maxY) minY = maxY = CGRectGetMidY(bounds) - state.baseCenter.y;

    if (state.offset.x < minX) {
        state.offset.x = minX;
        state.velocity.x = fabs(state.velocity.x) * restitution;
    } else if (state.offset.x > maxX) {
        state.offset.x = maxX;
        state.velocity.x = -fabs(state.velocity.x) * restitution;
    }

    if (state.offset.y < minY) {
        state.offset.y = minY;
        state.velocity.y = fabs(state.velocity.y) * restitution;
    } else if (state.offset.y > maxY) {
        state.offset.y = maxY;
        state.velocity.y = -fabs(state.velocity.y) * restitution;
    }
}

- (void)resolveCollisionsForPage:(LGPageState *)page {
    NSArray<LGIconState *> *states = page.icons;
    const CGFloat collisionRestitution = 0.30;
    const CGFloat separationSlop = 0.35;

    for (NSUInteger first = 0; first < states.count; first++) {
        LGIconState *a = states[first];
        UIView *viewA = a.view;
        if (!viewA || viewA.hidden || viewA.alpha < 0.05) continue;

        CGFloat radiusA = MIN(a.size.width, a.size.height) * 0.38;
        if (radiusA <= 0.0) continue;

        for (NSUInteger second = first + 1; second < states.count; second++) {
            LGIconState *b = states[second];
            UIView *viewB = b.view;
            if (!viewB || viewB.hidden || viewB.alpha < 0.05) continue;

            CGFloat radiusB = MIN(b.size.width, b.size.height) * 0.38;
            if (radiusB <= 0.0) continue;

            CGPoint centerA = CGPointMake(a.baseCenter.x + a.offset.x,
                                          a.baseCenter.y + a.offset.y);
            CGPoint centerB = CGPointMake(b.baseCenter.x + b.offset.x,
                                          b.baseCenter.y + b.offset.y);
            CGFloat dx = centerB.x - centerA.x;
            CGFloat dy = centerB.y - centerA.y;
            CGFloat distanceSquared = dx * dx + dy * dy;
            CGFloat minimumDistance = radiusA + radiusB;

            if (distanceSquared >= minimumDistance * minimumDistance) continue;

            CGFloat distance = sqrt(MAX(distanceSquared, 0.0));
            CGPoint normal = CGPointZero;
            if (distance > 0.001) {
                normal = CGPointMake(dx / distance, dy / distance);
            } else {
                normal = CGPointMake(1.0, 0.0);
            }

            CGFloat inverseMassA = 1.0 / MAX(1.0, a.size.width * a.size.height);
            CGFloat inverseMassB = 1.0 / MAX(1.0, b.size.width * b.size.height);
            CGFloat inverseMassSum = inverseMassA + inverseMassB;
            CGFloat penetration = minimumDistance - distance;
            CGFloat correction = (MAX(0.0, penetration - separationSlop) / inverseMassSum) * 0.82;

            a.offset = CGPointMake(a.offset.x - normal.x * correction * inverseMassA,
                                   a.offset.y - normal.y * correction * inverseMassA);
            b.offset = CGPointMake(b.offset.x + normal.x * correction * inverseMassB,
                                   b.offset.y + normal.y * correction * inverseMassB);

            CGFloat relativeNormalVelocity =
                (b.velocity.x - a.velocity.x) * normal.x +
                (b.velocity.y - a.velocity.y) * normal.y;

            if (relativeNormalVelocity < 0.0) {
                CGFloat impulse = -(1.0 + collisionRestitution) *
                                  relativeNormalVelocity / inverseMassSum;
                a.velocity = CGPointMake(a.velocity.x - impulse * inverseMassA * normal.x,
                                         a.velocity.y - impulse * inverseMassA * normal.y);
                b.velocity = CGPointMake(b.velocity.x + impulse * inverseMassB * normal.x,
                                         b.velocity.y + impulse * inverseMassB * normal.y);
            }
        }
    }
}

- (void)stepWithGravity:(CMAcceleration)gravity deltaTime:(NSTimeInterval)dt {
    const CGFloat acceleration = 1050.0;
    const CGFloat edgeBounce = 0.42;
    const CGFloat friction = pow(0.985, dt * 60.0);
    const CGFloat maxSpeed = 2600.0;

    for (LGPageState *page in self.pages.objectEnumerator) {
        UIView *listView = page.listView;
        if (!listView || !listView.window || listView.hidden || listView.alpha < 0.05) continue;

        CGRect visibleRect = [listView convertRect:listView.bounds toView:listView.window];
        if (!CGRectIntersectsRect(visibleRect, listView.window.bounds)) continue;

        for (NSInteger index = (NSInteger)page.icons.count - 1; index >= 0; index--) {
            UIView *view = page.icons[(NSUInteger)index].view;
            if (!view || view.superview != listView) {
                [page.icons removeObjectAtIndex:(NSUInteger)index];
            }
        }

        CGRect bounds = listView.bounds;
        for (LGIconState *state in page.icons) {
            UIView *view = state.view;
            if (!view || view.hidden || view.alpha < 0.05) continue;

            CGPoint velocity = state.velocity;
            CGPoint offset = state.offset;

            velocity.x += gravity.x * acceleration * dt;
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

            state.offset = offset;
            state.velocity = velocity;
            [self constrainState:state toBounds:bounds restitution:edgeBounce];
        }

        [self resolveCollisionsForPage:page];

        for (LGIconState *state in page.icons) {
            UIView *view = state.view;
            if (!view || view.superview != listView) continue;

            [self constrainState:state toBounds:bounds restitution:edgeBounce];
            CGAffineTransform translation =
                CGAffineTransformMakeTranslation(state.offset.x, state.offset.y);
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

- (void)shutdown {
    [self onMain:^{
        self.active = NO;
        [self.motionManager stopDeviceMotionUpdates];

        for (LGPageState *page in self.pages.objectEnumerator) {
            [self restorePage:page animated:NO];
        }
    }];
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
