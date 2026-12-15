#import <objc/runtime.h>
#import <objc/message.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "LarptokHeaders.h"
#import "LTManager.h"
#import "LTSetupViewController.h"

static UIViewController *lt_topMostController(void) {
    UIViewController *vc = [UIApplication sharedApplication].keyWindow.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

static AWEURLModel *lt_makeURLModel(NSString *urlString) {
    AWEURLModel *m = [NSClassFromString(@"AWEURLModel") new];
    if (urlString.length) m.originURLList = @[urlString];
    return m;
}

static BOOL lt_isSpoofTarget(id self_) {
    LTManager *m = [LTManager shared];
    if (!m.isConfigured) return NO;
    NSString *realUID = [[NSUserDefaults standardUserDefaults] stringForKey:@"LT_RealUID"];
    if (!realUID.length) return YES;
    NSString *rawUID = objc_getAssociatedObject(self_, "lt_rawUID");
    return !rawUID || [rawUID isEqualToString:realUID];
}

// ── UIApplication ──────────────────────────────────────────────────────────────

static IMP orig_didFinishLaunching;
static BOOL lt_didFinishLaunching(id self, SEL _cmd, UIApplication *app, NSDictionary *opts) {
    BOOL r = ((BOOL(*)(id,SEL,UIApplication*,NSDictionary*))orig_didFinishLaunching)(self, _cmd, app, opts);
    if (![[LTManager shared] isConfigured]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIViewController *top = lt_topMostController();
            [LTSetupViewController presentFromViewController:top onComplete:^{}];
        });
    }
    return r;
}

// ── TIKTOKProfileHeaderViewController ─────────────────────────────────────────

static IMP orig_viewWillAppear;
static void lt_viewWillAppear(id self, SEL _cmd, BOOL animated) {
    ((void(*)(id,SEL,BOOL))orig_viewWillAppear)(self, _cmd, animated);
    AWEUserModel *u = ((AWEUserModel*(*)(id,SEL))objc_msgSend)(self, NSSelectorFromString(@"userModel"));
    NSString *uid = ((NSString*(*)(id,SEL))objc_msgSend)(u, NSSelectorFromString(@"uniqueId"));
    if (uid.length && ![uid isEqualToString:[LTManager shared].spoofedUsername]) {
        [[NSUserDefaults standardUserDefaults] setObject:uid forKey:@"LT_RealUID"];
    }
}

// ── AWEUserModel ───────────────────────────────────────────────────────────────

static IMP orig_uniqueId;
static NSString* lt_uniqueId(id self, SEL _cmd) {
    NSString *orig = ((NSString*(*)(id,SEL))orig_uniqueId)(self, _cmd);
    NSString *realUID = [[NSUserDefaults standardUserDefaults] stringForKey:@"LT_RealUID"];
    LTManager *m = [LTManager shared];
    if (!m.isConfigured) return orig;
    if (!realUID.length || [orig isEqualToString:realUID]) {
        objc_setAssociatedObject(self, "lt_rawUID", orig, OBJC_ASSOCIATION_COPY_NONATOMIC);
        return m.spoofedUsername ?: orig;
    }
    return orig;
}

static IMP orig_nickname;
static NSString* lt_nickname(id self, SEL _cmd) {
    NSString *orig = ((NSString*(*)(id,SEL))orig_nickname)(self, _cmd);
    if (!lt_isSpoofTarget(self)) return orig;
    return [LTManager shared].spoofedNickname ?: orig;
}

static IMP orig_socialName;
static NSString* lt_socialName(id self, SEL _cmd) {
    if (!lt_isSpoofTarget(self)) return ((NSString*(*)(id,SEL))orig_socialName)(self, _cmd);
    return [LTManager shared].spoofedNickname ?: ((NSString*(*)(id,SEL))orig_socialName)(self, _cmd);
}

static IMP orig_signature;
static NSString* lt_signature(id self, SEL _cmd) {
    NSString *orig = ((NSString*(*)(id,SEL))orig_signature)(self, _cmd);
    if (!lt_isSpoofTarget(self)) return orig;
    return [LTManager shared].spoofedBio ?: orig;
}

static IMP orig_followerCount;
static long long lt_followerCount(id self, SEL _cmd) {
    LTManager *m = [LTManager shared];
    if (!lt_isSpoofTarget(self) || !m.spoofedFollowers) return ((long long(*)(id,SEL))orig_followerCount)(self, _cmd);
    return m.spoofedFollowers.longLongValue;
}

static IMP orig_followingCount;
static long long lt_followingCount(id self, SEL _cmd) {
    LTManager *m = [LTManager shared];
    if (!lt_isSpoofTarget(self) || !m.spoofedFollowing) return ((long long(*)(id,SEL))orig_followingCount)(self, _cmd);
    return m.spoofedFollowing.longLongValue;
}

static IMP orig_diggCount;
static long long lt_diggCount(id self, SEL _cmd) {
    LTManager *m = [LTManager shared];
    if (!lt_isSpoofTarget(self) || !m.spoofedLikes) return ((long long(*)(id,SEL))orig_diggCount)(self, _cmd);
    return m.spoofedLikes.longLongValue;
}

static IMP orig_awemeCount;
static long long lt_awemeCount(id self, SEL _cmd) {
    LTManager *m = [LTManager shared];
    if (!lt_isSpoofTarget(self) || !m.spoofedVideoCount) return ((long long(*)(id,SEL))orig_awemeCount)(self, _cmd);
    return m.spoofedVideoCount.longLongValue;
}

static AWEURLModel* lt_spoofedAvatar_imp(id self, SEL _cmd) {
    LTManager *m = [LTManager shared];
    if (!m.isConfigured || !m.spoofedAvatarURL.length || !lt_isSpoofTarget(self)) return nil;
    return lt_makeURLModel(m.spoofedAvatarURL);
}

static IMP orig_avatarThumb;
static AWEURLModel* lt_avatarThumb(id self, SEL _cmd) {
    AWEURLModel *spoofed = lt_spoofedAvatar_imp(self, _cmd);
    return spoofed ?: ((AWEURLModel*(*)(id,SEL))orig_avatarThumb)(self, _cmd);
}

static IMP orig_avatarMedium;
static AWEURLModel* lt_avatarMedium(id self, SEL _cmd) {
    AWEURLModel *spoofed = lt_spoofedAvatar_imp(self, _cmd);
    return spoofed ?: ((AWEURLModel*(*)(id,SEL))orig_avatarMedium)(self, _cmd);
}

static IMP orig_avatarLarger;
static AWEURLModel* lt_avatarLarger(id self, SEL _cmd) {
    AWEURLModel *spoofed = lt_spoofedAvatar_imp(self, _cmd);
    return spoofed ?: ((AWEURLModel*(*)(id,SEL))orig_avatarLarger)(self, _cmd);
}

// ── Jailbreak bypasses ─────────────────────────────────────────────────────────

static BOOL lt_returnNO(id self, SEL _cmd) { return NO; }
static BOOL lt_returnYES(id self, SEL _cmd) { return YES; }

// ── Swizzle helpers ────────────────────────────────────────────────────────────

static IMP lt_swizzleInstance(Class cls, SEL sel, IMP newImp) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NULL;
    return method_setImplementation(m, newImp);
}

static void lt_swizzleClass(Class cls, SEL sel, IMP newImp) {
    Method m = class_getClassMethod(cls, sel);
    if (m) method_setImplementation(m, newImp);
}

// ── Init ───────────────────────────────────────────────────────────────────────

__attribute__((constructor))
static void LarptokInit(void) {
    // UIApplication — available immediately
    orig_didFinishLaunching = lt_swizzleInstance(
        [UIApplication class],
        @selector(application:didFinishLaunchingWithOptions:),
        (IMP)lt_didFinishLaunching);

    // TikTok classes load after the binary — delay slightly
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{

        Class profileVC = NSClassFromString(@"TIKTOKProfileHeaderViewController");
        if (profileVC)
            orig_viewWillAppear = lt_swizzleInstance(profileVC, @selector(viewWillAppear:), (IMP)lt_viewWillAppear);

        Class userModel = NSClassFromString(@"AWEUserModel");
        if (userModel) {
            orig_uniqueId      = lt_swizzleInstance(userModel, @selector(uniqueId),      (IMP)lt_uniqueId);
            orig_nickname      = lt_swizzleInstance(userModel, @selector(nickname),      (IMP)lt_nickname);
            orig_socialName    = lt_swizzleInstance(userModel, @selector(socialName),    (IMP)lt_socialName);
            orig_signature     = lt_swizzleInstance(userModel, @selector(signature),     (IMP)lt_signature);
            orig_followerCount = lt_swizzleInstance(userModel, @selector(followerCount), (IMP)lt_followerCount);
            orig_followingCount= lt_swizzleInstance(userModel, @selector(followingCount),(IMP)lt_followingCount);
            orig_diggCount     = lt_swizzleInstance(userModel, @selector(diggCount),     (IMP)lt_diggCount);
            orig_awemeCount    = lt_swizzleInstance(userModel, @selector(awemeCount),    (IMP)lt_awemeCount);
            orig_avatarThumb   = lt_swizzleInstance(userModel, @selector(avatarThumb),   (IMP)lt_avatarThumb);
            orig_avatarMedium  = lt_swizzleInstance(userModel, @selector(avatarMedium),  (IMP)lt_avatarMedium);
            orig_avatarLarger  = lt_swizzleInstance(userModel, @selector(avatarLarger),  (IMP)lt_avatarLarger);
            class_addMethod(userModel, @selector(lt_spoofedAvatar), (IMP)lt_spoofedAvatar_imp, "@@:");
        }

        // Jailbreak bypasses
        Class bdaHelper = NSClassFromString(@"BDADeviceHelper");
        if (bdaHelper) lt_swizzleClass(bdaHelper, NSSelectorFromString(@"isJailBroken"), (IMP)lt_returnNO);

        lt_swizzleInstance([UIDevice class], NSSelectorFromString(@"btd_isJailBroken"), (IMP)lt_returnNO);

        Class ttInstall = NSClassFromString(@"TTInstallUtil");
        if (ttInstall) lt_swizzleClass(ttInstall, NSSelectorFromString(@"isJailBroken"), (IMP)lt_returnNO);

        Class gulEnv = NSClassFromString(@"GULAppEnvironmentUtil");
        if (gulEnv) {
            lt_swizzleClass(gulEnv, NSSelectorFromString(@"isSimulator"),    (IMP)lt_returnNO);
            lt_swizzleClass(gulEnv, NSSelectorFromString(@"isFromAppStore"), (IMP)lt_returnYES);
        }

        Class apmMgr = NSClassFromString(@"AWEAPMManager");
        if (apmMgr) lt_swizzleInstance(apmMgr, NSSelectorFromString(@"isJailBreak"), (IMP)lt_returnNO);
    });
}
