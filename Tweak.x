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

static BOOL lt_isSpoofTarget(AWEUserModel *self_) {
    LTManager *m = [LTManager shared];
    if (!m.isConfigured) return NO;
    NSString *realUID = [[NSUserDefaults standardUserDefaults] stringForKey:@"LT_RealUID"];
    // Before we've captured real UID spoof everything; after, only spoof the real user's model
    if (!realUID.length) return YES;
    NSString *rawUID = objc_getAssociatedObject(self_, "lt_rawUID");
    return !rawUID || [rawUID isEqualToString:realUID];
}

%hook AWEUserModel

- (NSString *)uniqueId {
    NSString *orig = %orig;
    NSString *realUID = [[NSUserDefaults standardUserDefaults] stringForKey:@"LT_RealUID"];
    LTManager *m = [LTManager shared];
    if (!m.isConfigured) return orig;
    if (!realUID.length || [orig isEqualToString:realUID]) {
        objc_setAssociatedObject(self, "lt_rawUID", orig, OBJC_ASSOCIATION_COPY_NONATOMIC);
        return m.spoofedUsername ?: orig;
    }
    return orig;
}

- (NSString *)nickname {
    NSString *orig = %orig;
    LTManager *m = [LTManager shared];
    if (!lt_isSpoofTarget(self)) return orig;
    return m.spoofedNickname ?: orig;
}

- (NSString *)socialName { return [self nickname]; }

- (NSString *)signature {
    NSString *orig = %orig;
    LTManager *m = [LTManager shared];
    if (!lt_isSpoofTarget(self)) return orig;
    return m.spoofedBio ?: orig;
}

- (long long)followerCount {
    long long orig = %orig;
    LTManager *m = [LTManager shared];
    if (!lt_isSpoofTarget(self) || !m.spoofedFollowers) return orig;
    return m.spoofedFollowers.longLongValue;
}

- (long long)followingCount {
    long long orig = %orig;
    LTManager *m = [LTManager shared];
    if (!lt_isSpoofTarget(self) || !m.spoofedFollowing) return orig;
    return m.spoofedFollowing.longLongValue;
}

- (long long)diggCount {
    long long orig = %orig;
    LTManager *m = [LTManager shared];
    if (!lt_isSpoofTarget(self) || !m.spoofedLikes) return orig;
    return m.spoofedLikes.longLongValue;
}

- (long long)awemeCount {
    long long orig = %orig;
    LTManager *m = [LTManager shared];
    if (!lt_isSpoofTarget(self) || !m.spoofedVideoCount) return orig;
    return m.spoofedVideoCount.longLongValue;
}

- (AWEURLModel *)avatarThumb  { return [self lt_spoofedAvatar] ?: %orig; }
- (AWEURLModel *)avatarMedium { return [self lt_spoofedAvatar] ?: %orig; }
- (AWEURLModel *)avatarLarger { return [self lt_spoofedAvatar] ?: %orig; }

%new
- (AWEURLModel *)lt_spoofedAvatar {
    LTManager *m = [LTManager shared];
    if (!m.isConfigured || !m.spoofedAvatarURL.length) return nil;
    if (!lt_isSpoofTarget(self)) return nil;
    return lt_makeURLModel(m.spoofedAvatarURL);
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
+ (BOOL)isSimulator    { return NO; }
+ (BOOL)isFromAppStore { return YES; }
%end

%hook AWEAPMManager
- (BOOL)isJailBreak { return NO; }
%end
