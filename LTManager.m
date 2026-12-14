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

#define STRPROP(name, key) \
- (NSString *)name { return [UD stringForKey:KEY(key)]; } \
- (void)set##name:(NSString *)v { [UD setObject:v forKey:KEY(key)]; }

STRPROP(spoofedUsername,  @"Username")
STRPROP(spoofedNickname,  @"Nickname")
STRPROP(spoofedBio,       @"Bio")
STRPROP(spoofedAvatarURL, @"AvatarURL")

#define NUMPROP(name, key) \
- (NSNumber *)name { return [UD objectForKey:KEY(key)]; } \
- (void)set##name:(NSNumber *)v { [UD setObject:v forKey:KEY(key)]; }

NUMPROP(spoofedFollowers,  @"Followers")
NUMPROP(spoofedFollowing,  @"Following")
NUMPROP(spoofedLikes,      @"Likes")
NUMPROP(spoofedVideoCount, @"VideoCount")

- (UIImage *)spoofedAvatarImage { return _cachedAvatar; }
- (void)setSpoofedAvatarImage:(UIImage *)img { _cachedAvatar = img; }

- (BOOL)isConfigured {
    return [[UD stringForKey:KEY(@"Username")] length] > 0;
}

- (void)saveUserData:(NSDictionary *)d {
    [UD setObject:d[@"username"]   forKey:KEY(@"Username")];
    [UD setObject:d[@"nickname"]   forKey:KEY(@"Nickname")];
    [UD setObject:d[@"bio"] ?: @"" forKey:KEY(@"Bio")];
    [UD setObject:d[@"avatarURL"]  forKey:KEY(@"AvatarURL")];
    [UD setObject:d[@"followers"]  forKey:KEY(@"Followers")];
    [UD setObject:d[@"following"]  forKey:KEY(@"Following")];
    [UD setObject:d[@"likes"]      forKey:KEY(@"Likes")];
    [UD setObject:d[@"videoCount"] forKey:KEY(@"VideoCount")];
    _cachedAvatar = nil;
}

- (void)resetIdentity {
    for (NSString *k in @[@"Username",@"Nickname",@"Bio",@"AvatarURL",
                          @"Followers",@"Following",@"Likes",@"VideoCount",@"RealUID"])
        [UD removeObjectForKey:KEY(k)];
    _cachedAvatar = nil;
}

@end
