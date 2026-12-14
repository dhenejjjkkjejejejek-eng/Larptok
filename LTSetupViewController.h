#import <UIKit/UIKit.h>

@interface LTSetupViewController : UINavigationController
@property(nonatomic, copy) void (^onComplete)(void);
+ (instancetype)presentFromViewController:(UIViewController *)parent onComplete:(void(^)(void))block;
@end
