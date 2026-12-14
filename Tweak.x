#import "LarptokHeaders.h"
#import "LTManager.h"
#import "LTSetupViewController.h"

// ─── helpers ──────────────────────────────────────────────────────────────────

UIViewController *lt_topMostController(void) {
    UIViewController *vc = [UIApplication sharedApplication].keyWindow.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

static AWEURLModel *lt_makeURLModel(NSString *urlString) {
    AWEURLModel *m = [NSClassFromString(@"AWEURLModel") new];
    if (urlString.length) m.originURLList = @[urlString];
    return m;
}

// ─── First launch setup ────────────────────────────────────────────────────────

%hook UIApplication

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    BOOL r = %orig;
    if (![[LTManager shared] isConfigured]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *top = lt_topMostController();
            [LTSetupViewController presentFromViewController:top onComplete:^{}];
        });
    }
    return r;
}

%end

// ─── Capture real logged-in UID ───────────────────────────────────────────────

%hook TIKTOKProfileHeaderViewController

- (void)viewWillAppear:(BOOL)a {
    %orig;
    AWEUserModel *u = [self userModel];
    NSString *uid = u.uniqueId;
    if (uid.length && ![uid isEqualToString:[LTManager shared].spoofedUsername]) {
        [[NSUserDefaults standardUserDefaults] setObject:uid forKey:@"LT_RealUID"];
    }
}

%end

// ─── AWEUserModel spoof ───────────────────────────────────────────────────────

static BOOL lt_isMyUser(AWEUserModel *self_) {
    if (![[LTManager shared] isConfigured]) return NO;
    NSString *realUID = [[NSUserDefaults standardUserDefaults] stringForKey:@"LT_RealUID"];
    NSString *uid = [[LTManager shared] spoofedUsername];
    if (!realUID.length) return YES; // before we've seen the real UID, spoof everything
    // %orig would recurse — read the ivar directly by looking at superclass chain
    // We key off the stored real UID vs the raw value via associated objects trick
    return [realUID isEqualToString:objc_getAssociatedObject(self_, @selector(uniqueId))] ||
           [realUID isEqualToString:uid]; // fallback
}

%hook AWEUserModel

%new
- (NSString *)lt_rawUniqueId {
    return %orig;
}

- (NSString *)uniqueId {
    NSString *orig = %orig;
    NSString *realUID = [[NSUserDefaults standardUserDefaults] stringForKey:@"LT_RealUID"];
    LTManager *m = [LTManager shared];
    if (!m.isConfigured) return orig;
    // spoof if this is the logged-in account
    if (!realUID.length || [orig isEqualToString:realUID])
        return m.spoofedUsername ?: orig;
    return orig;
}

- (NSString *)nickname {
    NSString *orig = %orig;
    NSString *realUID = [[NSUserDefaults standardUserDefaults] stringForKey:@"LT_RealUID"];
    LTManager *m = [LTManager shared];
    if (!m.isConfigured) return orig;
    NSString *myUID = [[NSUserDefaults standardUserDefaults] stringForKey:@"LT_RealUID"];
    // We detect "my" profile by checking if uniqueId matches the real user
    NSString *uid = [self uniqueId]; // already spoofed
    if ([uid isEqualToString:m.spoofedUsername] || !myUID.length)
        return m.spoofedNickname ?: orig;
    return orig;
}

- (NSString *)socialName { return [self nickname]; }

- (NSString *)signature {
    NSString *orig = %orig;
    LTManager *m = [LTManager shared];
    if (!m.isConfigured) return orig;
    NSString *uid = [self uniqueId];
    if ([uid isEqualToString:m.spoofedUsername])
        return m.spoofedBio ?: orig;
    return orig;
}

- (long long)followerCount {
    long long orig = %orig;
    LTManager *m = [LTManager shared];
    if (!m.isConfigured || !m.spoofedFollowers) return orig;
    NSString *uid = [self uniqueId];
    if ([uid isEqualToString:m.spoofedUsername])
        return m.spoofedFollowers.longLongValue;
    return orig;
}

- (long long)followingCount {
    long long orig = %orig;
    LTManager *m = [LTManager shared];
    if (!m.isConfigured || !m.spoofedFollowing) return orig;
    NSString *uid = [self uniqueId];
    if ([uid isEqualToString:m.spoofedUsername])
        return m.spoofedFollowing.longLongValue;
    return orig;
}

- (long long)diggCount {
    long long orig = %orig;
    LTManager *m = [LTManager shared];
    if (!m.isConfigured || !m.spoofedLikes) return orig;
    NSString *uid = [self uniqueId];
    if ([uid isEqualToString:m.spoofedUsername])
        return m.spoofedLikes.longLongValue;
    return orig;
}

- (long long)awemeCount {
    long long orig = %orig;
    LTManager *m = [LTManager shared];
    if (!m.isConfigured || !m.spoofedVideoCount) return orig;
    NSString *uid = [self uniqueId];
    if ([uid isEqualToString:m.spoofedUsername])
        return m.spoofedVideoCount.longLongValue;
    return orig;
}

- (AWEURLModel *)avatarThumb  { return [self lt_spoofedAvatar] ?: %orig; }
- (AWEURLModel *)avatarMedium { return [self lt_spoofedAvatar] ?: %orig; }
- (AWEURLModel *)avatarLarger { return [self lt_spoofedAvatar] ?: %orig; }

%new
- (AWEURLModel *)lt_spoofedAvatar {
    LTManager *m = [LTManager shared];
    if (!m.isConfigured || !m.spoofedAvatarURL.length) return nil;
    NSString *uid = [self uniqueId];
    if ([uid isEqualToString:m.spoofedUsername])
        return lt_makeURLModel(m.spoofedAvatarURL);
    return nil;
}

%end

// ─── Jailbreak detection bypasses ─────────────────────────────────────────────

%hook BDADeviceHelper
+ (BOOL)isJailBroken { return NO; }
%end

%hook UIDevice
- (BOOL)btd_isJailBroken { return NO; }
%end

%hook TTInstallUtil
+ (BOOL)isJailBroken { return NO; }
%end

%hook GULAppEnvironmentUtil
+ (BOOL)isSimulator  { return NO; }
+ (BOOL)isFromAppStore { return YES; }
%end

%hook AWEAPMManager
- (BOOL)isJailBreak { return NO; }
%end
