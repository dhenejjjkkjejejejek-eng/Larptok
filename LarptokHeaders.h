#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

@interface AWEURLModel : NSObject
@property(nonatomic, strong) NSArray *originURLList;
@end

@interface AWEUserModel : NSObject
@property(nonatomic, copy) NSString *uniqueId;
@property(nonatomic, copy) NSString *nickname;
@property(nonatomic, copy) NSString *socialName;
@property(nonatomic, copy) NSString *signature;
@property(nonatomic, strong) AWEURLModel *avatarThumb;
@property(nonatomic, strong) AWEURLModel *avatarMedium;
@property(nonatomic, strong) AWEURLModel *avatarLarger;
@property(nonatomic, assign) long long followerCount;
@property(nonatomic, assign) long long followingCount;
@property(nonatomic, assign) long long diggCount;
@property(nonatomic, assign) long long awemeCount;
// Larptok-added method (declared here so hooks can call it)
- (AWEURLModel *)lt_spoofedAvatar;
@end

@interface TIKTOKProfileHeaderViewController : UIViewController
- (AWEUserModel *)userModel;
@end

UIViewController *lt_topMostController(void);
