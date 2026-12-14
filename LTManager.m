#import "LTManager.h"

#define UD [NSUserDefaults standardUserDefaults]
#define KEY(x) [@"LT_" stringByAppendingString:(x)]

@implementation LTManager {
    UIImage *_cachedAvatar;
}

+ (instancetype)shared {
    static LTManager *s; static dispatch_once_t t;
    dispatch_once(&t, ^{ s = [LTManager new]; });
    return s;
}

// Use @dynamic + explicit get/set to avoid unused-ivar warnings
@dynamic spoofedUsername, spoofedNickname, spoofedBio, spoofedAvatarURL;
@dynamic spoofedFollowers, spoofedFollowing, spoofedLikes, spoofedVideoCount;

- (NSString *)spoofedUsername  { return [UD stringForKey:KEY(@"Username")]; }
- (void)setSpoofedUsername:(NSString *)v  { [UD setObject:v forKey:KEY(@"Username")]; }

- (NSString *)spoofedNickname  { return [UD stringForKey:KEY(@"Nickname")]; }
- (void)setSpoofedNickname:(NSString *)v  { [UD setObject:v forKey:KEY(@"Nickname")]; }

- (NSString *)spoofedBio       { return [UD stringForKey:KEY(@"Bio")]; }
- (void)setSpoofedBio:(NSString *)v       { [UD setObject:v forKey:KEY(@"Bio")]; }

- (NSString *)spoofedAvatarURL { return [UD stringForKey:KEY(@"AvatarURL")]; }
- (void)setSpoofedAvatarURL:(NSString *)v { [UD setObject:v forKey:KEY(@"AvatarURL")]; }

- (NSNumber *)spoofedFollowers  { return [UD objectForKey:KEY(@"Followers")]; }
- (void)setSpoofedFollowers:(NSNumber *)v  { [UD setObject:v forKey:KEY(@"Followers")]; }

- (NSNumber *)spoofedFollowing  { return [UD objectForKey:KEY(@"Following")]; }
- (void)setSpoofedFollowing:(NSNumber *)v  { [UD setObject:v forKey:KEY(@"Following")]; }

- (NSNumber *)spoofedLikes      { return [UD objectForKey:KEY(@"Likes")]; }
- (void)setSpoofedLikes:(NSNumber *)v      { [UD setObject:v forKey:KEY(@"Likes")]; }

- (NSNumber *)spoofedVideoCount { return [UD objectForKey:KEY(@"VideoCount")]; }
- (void)setSpoofedVideoCount:(NSNumber *)v { [UD setObject:v forKey:KEY(@"VideoCount")]; }

- (UIImage *)spoofedAvatarImage { return _cachedAvatar; }
- (void)setSpoofedAvatarImage:(UIImage *)img { _cachedAvatar = img; }

- (BOOL)isConfigured {
    return [[UD stringForKey:KEY(@"Username")] length] > 0;
}

- (void)saveUserData:(NSDictionary *)d {
    [UD setObject:d[@"username"]    forKey:KEY(@"Username")];
    [UD setObject:d[@"nickname"]    forKey:KEY(@"Nickname")];
    [UD setObject:d[@"bio"] ?: @"" forKey:KEY(@"Bio")];
    [UD setObject:d[@"avatarURL"]   forKey:KEY(@"AvatarURL")];
    [UD setObject:d[@"followers"]   forKey:KEY(@"Followers")];
    [UD setObject:d[@"following"]   forKey:KEY(@"Following")];
    [UD setObject:d[@"likes"]       forKey:KEY(@"Likes")];
    [UD setObject:d[@"videoCount"]  forKey:KEY(@"VideoCount")];
    _cachedAvatar = nil;
}

- (void)resetIdentity {
    for (NSString *k in @[@"Username",@"Nickname",@"Bio",@"AvatarURL",
                          @"Followers",@"Following",@"Likes",@"VideoCount",@"RealUID"])
        [UD removeObjectForKey:KEY(k)];
    _cachedAvatar = nil;
}

@end
