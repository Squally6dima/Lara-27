#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LGGravityManager : NSObject

+ (instancetype)sharedManager;
- (void)registerListView:(UIView *)listView;
- (void)unregisterListView:(UIView *)listView;
- (void)toggleGravity;
- (void)shutdown;

@end

NS_ASSUME_NONNULL_END
