#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface LTManager : NSObject

+ (instancetype)shared;

@property(nonatomic, copy) NSString *spoofedUsername;     // @handle
@property(nonatomic, copy) NSString *spoofedNickname;     // display name
@property(nonatomic, copy) NSString *spoofedBio;          // signature
@property(nonatomic, copy) NSString *spoofedAvatarURL;
@property(nonatomic, strong) UIImage *spoofedAvatarImage; // cached

@property(nonatomic, strong) NSNumber *spoofedFollowers;
@property(nonatomic, strong) NSNumber *spoofedFollowing;
@property(nonatomic, strong) NSNumber *spoofedLikes;
@property(nonatomic, strong) NSNumber *spoofedVideoCount;

- (BOOL)isConfigured;
- (void)resetIdentity;
- (void)saveUserData:(NSDictionary *)data; // keys: username,nickname,bio,avatarURL,followers,following,likes,videoCount

@end
