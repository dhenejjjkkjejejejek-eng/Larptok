#import <objc/runtime.h>
#import <objc/message.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "LarptokHeaders.h"
#import "LTManager.h"
#import "LTSetupViewController.h"

// ── Logging ───────────────────────────────────────────────────────────────────

static void LTLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSLog(@"[Larptok] %@", msg);
    NSString *dir  = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *path = [dir stringByAppendingPathComponent:@"larptok.log"];
    NSString *line = [NSString stringWithFormat:@"%@  %@\n", [NSDate date], msg];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!fh) {
        [line writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil];
    } else {
        [fh seekToEndOfFile];
        [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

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
    if (objc_getAssociatedObject(self_, "lt_fakeUser")) return YES;
    NSString *realUID = [[NSUserDefaults standardUserDefaults] stringForKey:@"LT_RealUID"];
    if (!realUID.length) return YES;
    NSString *rawUID = objc_getAssociatedObject(self_, "lt_rawUID");
    return !rawUID || [rawUID isEqualToString:realUID];
}

// ── Fake logged-in user ─────────────────────────────────────────────────────────

static id lt_cachedFakeUser = nil;
static id lt_fakeUser(void) {
    if (![[LTManager shared] isConfigured]) return nil;
    if (lt_cachedFakeUser) return lt_cachedFakeUser;
    LTManager *m = [LTManager shared];
    Class cls = NSClassFromString(@"AWEUserModel");
    if (!cls) return nil;
    id u = [cls new];
    objc_setAssociatedObject(u, "lt_fakeUser", @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSDictionary *kv = @{
        @"uniqueId":  m.spoofedUsername ?: @"user",
        @"nickname":  m.spoofedNickname ?: @"",
        @"signature": m.spoofedBio ?: @"",
        @"userID":    @"88888888888",
        @"uid":       @"88888888888",
        @"secUID":    @"lt_fake_secuid",
    };
    for (NSString *k in kv) { @try { [u setValue:kv[k] forKey:k]; } @catch (__unused NSException *e) {} }
    @try { [u setValue:@(m.spoofedFollowers.longLongValue)  forKey:@"followerCount"];  } @catch (__unused NSException *e) {}
    @try { [u setValue:@(m.spoofedFollowing.longLongValue)  forKey:@"followingCount"]; } @catch (__unused NSException *e) {}
    @try { [u setValue:@(m.spoofedLikes.longLongValue)      forKey:@"diggCount"];      } @catch (__unused NSException *e) {}
    @try { [u setValue:@(m.spoofedVideoCount.longLongValue) forKey:@"awemeCount"];     } @catch (__unused NSException *e) {}
    lt_cachedFakeUser = u;
    LTLog(@"Built fake user: %@", m.spoofedUsername);
    return u;
}

// ── Account login-gate hooks (force logged-in + return fake user) ──────────────

// AWEACCUserServiceImpl
static IMP o_acc_isLogin, o_acc_isUserLogin, o_acc_currentLoginUserModel;
static BOOL h_acc_isLogin(id s, SEL c) {
    if ([[LTManager shared] isConfigured]) return YES;
    return o_acc_isLogin ? ((BOOL(*)(id,SEL))o_acc_isLogin)(s,c) : NO;
}
static BOOL h_acc_isUserLogin(id s, SEL c) {
    if ([[LTManager shared] isConfigured]) return YES;
    return o_acc_isUserLogin ? ((BOOL(*)(id,SEL))o_acc_isUserLogin)(s,c) : NO;
}
static id h_acc_currentLoginUserModel(id s, SEL c) {
    if ([[LTManager shared] isConfigured]) { id f = lt_fakeUser(); if (f) return f; }
    return o_acc_currentLoginUserModel ? ((id(*)(id,SEL))o_acc_currentLoginUserModel)(s,c) : nil;
}

// HTSAccountService
static IMP o_hts_isLogin, o_hts_currentAccountUser;
static BOOL h_hts_isLogin(id s, SEL c) {
    if ([[LTManager shared] isConfigured]) return YES;
    return o_hts_isLogin ? ((BOOL(*)(id,SEL))o_hts_isLogin)(s,c) : NO;
}
static id h_hts_currentAccountUser(id s, SEL c) {
    if ([[LTManager shared] isConfigured]) { id f = lt_fakeUser(); if (f) return f; }
    return o_hts_currentAccountUser ? ((id(*)(id,SEL))o_hts_currentAccountUser)(s,c) : nil;
}

// GECUserServiceImpl
static IMP o_gec_isLogin, o_gec_currentLoginUser;
static BOOL h_gec_isLogin(id s, SEL c) {
    if ([[LTManager shared] isConfigured]) return YES;
    return o_gec_isLogin ? ((BOOL(*)(id,SEL))o_gec_isLogin)(s,c) : NO;
}
static id h_gec_currentLoginUser(id s, SEL c) {
    if ([[LTManager shared] isConfigured]) { id f = lt_fakeUser(); if (f) return f; }
    return o_gec_currentLoginUser ? ((id(*)(id,SEL))o_gec_currentLoginUser)(s,c) : nil;
}

// BDAccountSessionXTTToken — low-level ByteDance session/token login check
static IMP o_bdx_isLogin;
static BOOL h_bdx_isLogin(id s, SEL c) {
    if ([[LTManager shared] isConfigured]) return YES;
    return o_bdx_isLogin ? ((BOOL(*)(id,SEL))o_bdx_isLogin)(s,c) : NO;
}

// TTKNUJLoginComponentProvider — New User Journey login panel component.
// Returning NO from canRun stops the journey from ever running the login step.
static IMP o_nujlogin_canRun;
static BOOL h_nujlogin_canRun(id s, SEL c, id a1, id a2) {
    if ([[LTManager shared] isConfigured]) { LTLog(@"Blocked NUJ login component"); return NO; }
    return o_nujlogin_canRun ? ((BOOL(*)(id,SEL,id,id))o_nujlogin_canRun)(s,c,a1,a2) : NO;
}

// TIKTOKOnboardingPresentHelper — presents the onboarding login panel.
static IMP o_onboard_present;
static void h_onboard_present(id s, SEL c) {
    if ([[LTManager shared] isConfigured]) { LTLog(@"Blocked onboarding present"); return; }
    if (o_onboard_present) ((void(*)(id,SEL))o_onboard_present)(s,c);
}

// ── Journey/onboarding class discovery ──────────────────────────────────────────

static void lt_discoverJourneyClasses(void) {
    LTLog(@"=== JOURNEY DISCOVERY START ===");
    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    for (unsigned int i = 0; i < count; i++) {
        Class c = classes[i];
        const char *cn = class_getName(c);
        if (!cn) continue;
        NSString *name = [NSString stringWithUTF8String:cn];
        NSString *nl = name.lowercaseString;
        if (![nl containsString:@"journey"] && ![nl containsString:@"onboard"] &&
            ![nl containsString:@"nuj"]) continue;
        NSMutableArray *hits = [NSMutableArray array];
        for (int pass = 0; pass < 2; pass++) {
            unsigned int mc = 0;
            Method *ms = class_copyMethodList(pass ? c : object_getClass(c), &mc);
            for (unsigned int j = 0; j < mc; j++) {
                NSString *sel = NSStringFromSelector(method_getName(ms[j]));
                NSString *sl = sel.lowercaseString;
                if ([sl containsString:@"should"] || [sl containsString:@"need"] ||
                    [sl containsString:@"skip"] || [sl containsString:@"show"] ||
                    [sl containsString:@"present"] || [sl containsString:@"guest"] ||
                    [sl containsString:@"login"] || [sl containsString:@"enabled"] ||
                    [sl containsString:@"start"] || [sl containsString:@"run"])
                    [hits addObject:[(pass?@"-":@"+") stringByAppendingString:sel]];
            }
            if (ms) free(ms);
        }
        if (hits.count) LTLog(@"JRNY %@ : %@", name, [hits componentsJoinedByString:@", "]);
    }
    if (classes) free(classes);
    LTLog(@"=== JOURNEY DISCOVERY END ===");
}

static void lt_navigateToMainApp(void) {
    // TTKTabBarController is already the root VC — the login screen is just
    // presented modally on top of it. Dismiss all presented VCs to get back.
    UIWindow *win = [UIApplication sharedApplication].keyWindow;
    UIViewController *root = win.rootViewController;
    LTLog(@"Dismissing login modal, root is: %@", NSStringFromClass([root class]));
    [root dismissViewControllerAnimated:YES completion:^{
        LTLog(@"Login dismissed — back to main app");
    }];
}

// ── UIApplication ──────────────────────────────────────────────────────────────

static IMP orig_didFinishLaunching;
static BOOL lt_didFinishLaunching(id self, SEL _cmd, UIApplication *app, NSDictionary *opts) {
    LTLog(@"didFinishLaunching — isConfigured=%d", [[LTManager shared] isConfigured]);
    BOOL r = ((BOOL(*)(id,SEL,UIApplication*,NSDictionary*))orig_didFinishLaunching)(self, _cmd, app, opts);
    if (![[LTManager shared] isConfigured]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            LTLog(@"Presenting setup screen");
            UIViewController *top = lt_topMostController();
            [LTSetupViewController presentFromViewController:top onComplete:^{
                LTLog(@"Setup complete — navigating to main app");
                lt_navigateToMainApp();
            }];
        });
    }
    return r;
}

// ── Broad login bypass ────────────────────────────────────────────────────────

static NSArray *lt_loginKeywords(void) {
    static NSArray *kw;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        kw = @[@"Login", @"Signup", @"SignUp", @"Register", @"Landing",
               @"Auth", @"Onboard", @"Welcome", @"Entry",
               @"Gate", @"Password", @"Phone", @"Email",
               @"Verify", @"OTP", @"Code", @"I18N"];
    });
    return kw;
}

// Guard: only present setup once at a time
static BOOL lt_setupPresenting = NO;

static IMP orig_baseViewDidAppear;
static void lt_baseViewDidAppear(id self, SEL _cmd, BOOL animated) {
    ((void(*)(id,SEL,BOOL))orig_baseViewDidAppear)(self, _cmd, animated);

    NSString *cn = NSStringFromClass([self class]);

    // Only care about TikTok's own classes
    if (![cn hasPrefix:@"AWE"] && ![cn hasPrefix:@"TT"] &&
        ![cn hasPrefix:@"TIKTOK"] && ![cn hasPrefix:@"Musically"]) return;

    LTLog(@"VC: %@", cn);

    NSString *cnLower = cn.lowercaseString;

    if (![[LTManager shared] isConfigured]) {
        // Not configured yet: on first login/signup VC, present our setup screen
        if (lt_setupPresenting) return;
        for (NSString *kw in lt_loginKeywords()) {
            if ([cnLower containsString:kw.lowercaseString]) {
                LTLog(@"Blocking login VC (setup): %@", cn);
                lt_setupPresenting = YES;
                dispatch_async(dispatch_get_main_queue(), ^{
                    UIViewController *top = lt_topMostController();
                    [LTSetupViewController presentFromViewController:top onComplete:^{
                        lt_setupPresenting = NO;
                        LTLog(@"Setup complete — navigating to main app");
                        lt_navigateToMainApp();
                    }];
                });
                return;
            }
        }
        return;
    }

    // Configured: we're faking "logged in" — any login/signup/onboarding screen
    // must be dismissed immediately so it never sits in front of the user.
    NSArray *hard = @[@"loginviewcontroller", @"signupviewcontroller",
                      @"onboardingviewcontroller", @"landingviewcontroller",
                      @"loginlanding", @"registerviewcontroller"];
    for (NSString *k in hard) {
        if ([cnLower containsString:k]) {
            LTLog(@"Dismissing login VC (configured): %@", cn);
            dispatch_async(dispatch_get_main_queue(), ^{ lt_navigateToMainApp(); });
            return;
        }
    }
}

// ── TIKTOKProfileHeaderViewController ─────────────────────────────────────────

static IMP orig_viewWillAppear;
static void lt_viewWillAppear(id self, SEL _cmd, BOOL animated) {
    ((void(*)(id,SEL,BOOL))orig_viewWillAppear)(self, _cmd, animated);
    AWEUserModel *u = ((AWEUserModel*(*)(id,SEL))objc_msgSend)(self, NSSelectorFromString(@"userModel"));
    NSString *uid = ((NSString*(*)(id,SEL))objc_msgSend)(u, NSSelectorFromString(@"uniqueId"));
    if (uid.length && ![uid isEqualToString:[LTManager shared].spoofedUsername]) {
        [[NSUserDefaults standardUserDefaults] setObject:uid forKey:@"LT_RealUID"];
        LTLog(@"Captured real UID: %@", uid);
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
    AWEURLModel *s = lt_spoofedAvatar_imp(self, _cmd);
    return s ?: ((AWEURLModel*(*)(id,SEL))orig_avatarThumb)(self, _cmd);
}

static IMP orig_avatarMedium;
static AWEURLModel* lt_avatarMedium(id self, SEL _cmd) {
    AWEURLModel *s = lt_spoofedAvatar_imp(self, _cmd);
    return s ?: ((AWEURLModel*(*)(id,SEL))orig_avatarMedium)(self, _cmd);
}

static IMP orig_avatarLarger;
static AWEURLModel* lt_avatarLarger(id self, SEL _cmd) {
    AWEURLModel *s = lt_spoofedAvatar_imp(self, _cmd);
    return s ?: ((AWEURLModel*(*)(id,SEL))orig_avatarLarger)(self, _cmd);
}

// ── Jailbreak bypasses ─────────────────────────────────────────────────────────

static BOOL lt_returnNO(id self, SEL _cmd)  { return NO;  }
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

// ── Account/login class discovery ──────────────────────────────────────────────
// Dumps every account/login/session manager class + its login-state / current-user
// methods so we know exactly what to hook to fake a logged-in session.

static void lt_discoverAccountClasses(void) {
    LTLog(@"=== ACCOUNT CLASS DISCOVERY START ===");
    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    for (unsigned int i = 0; i < count; i++) {
        Class c = classes[i];
        const char *cn = class_getName(c);
        if (!cn) continue;
        NSString *name = [NSString stringWithUTF8String:cn];
        NSString *nl = name.lowercaseString;
        if (![nl containsString:@"account"] && ![nl containsString:@"loginmanager"] &&
            ![nl containsString:@"usermanager"] && ![nl containsString:@"userservice"] &&
            ![nl containsString:@"loginmodel"]  && ![nl containsString:@"session"]) continue;

        NSMutableArray *hits = [NSMutableArray array];

        unsigned int mc = 0;
        Method *ms = class_copyMethodList(object_getClass(c), &mc); // class methods
        for (unsigned int j = 0; j < mc; j++) {
            NSString *sel = NSStringFromSelector(method_getName(ms[j]));
            NSString *sl = sel.lowercaseString;
            if ([sl containsString:@"login"] || [sl containsString:@"current"] ||
                [sl containsString:@"activeuser"] || [sl hasPrefix:@"user"] ||
                [sl containsString:@"signin"] || [sl containsString:@"isvalid"] ||
                [sl containsString:@"shared"] || [sl containsString:@"instance"])
                [hits addObject:[@"+" stringByAppendingString:sel]];
        }
        if (ms) free(ms);

        unsigned int mc2 = 0;
        Method *ms2 = class_copyMethodList(c, &mc2); // instance methods
        for (unsigned int j = 0; j < mc2; j++) {
            NSString *sel = NSStringFromSelector(method_getName(ms2[j]));
            NSString *sl = sel.lowercaseString;
            if ([sl containsString:@"login"] || [sl containsString:@"current"] ||
                [sl containsString:@"activeuser"] || [sl isEqualToString:@"user"] ||
                [sl isEqualToString:@"loginuser"] || [sl containsString:@"signin"] ||
                [sl containsString:@"isvalid"] || [sl containsString:@"islog"])
                [hits addObject:[@"-" stringByAppendingString:sel]];
        }
        if (ms2) free(ms2);

        if (hits.count) LTLog(@"ACCT %@ : %@", name, [hits componentsJoinedByString:@", "]);
    }
    if (classes) free(classes);
    LTLog(@"=== ACCOUNT CLASS DISCOVERY END ===");
}

// ── Constructor ────────────────────────────────────────────────────────────────

__attribute__((constructor))
static void LarptokInit(void) {
    LTLog(@"Larptok loading — iOS %@", [[UIDevice currentDevice] systemVersion]);

    orig_didFinishLaunching = lt_swizzleInstance(
        [UIApplication class],
        @selector(application:didFinishLaunchingWithOptions:),
        (IMP)lt_didFinishLaunching);

    orig_baseViewDidAppear = lt_swizzleInstance(
        [UIViewController class],
        @selector(viewDidAppear:),
        (IMP)lt_baseViewDidAppear);

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{

        Class profileVC = NSClassFromString(@"TIKTOKProfileHeaderViewController");
        if (profileVC) {
            orig_viewWillAppear = lt_swizzleInstance(profileVC, @selector(viewWillAppear:), (IMP)lt_viewWillAppear);
            LTLog(@"Hooked TIKTOKProfileHeaderViewController");
        }

        Class userModel = NSClassFromString(@"AWEUserModel");
        if (userModel) {
            orig_uniqueId       = lt_swizzleInstance(userModel, @selector(uniqueId),       (IMP)lt_uniqueId);
            orig_nickname       = lt_swizzleInstance(userModel, @selector(nickname),       (IMP)lt_nickname);
            orig_socialName     = lt_swizzleInstance(userModel, @selector(socialName),     (IMP)lt_socialName);
            orig_signature      = lt_swizzleInstance(userModel, @selector(signature),      (IMP)lt_signature);
            orig_followerCount  = lt_swizzleInstance(userModel, @selector(followerCount),  (IMP)lt_followerCount);
            orig_followingCount = lt_swizzleInstance(userModel, @selector(followingCount), (IMP)lt_followingCount);
            orig_diggCount      = lt_swizzleInstance(userModel, @selector(diggCount),      (IMP)lt_diggCount);
            orig_awemeCount     = lt_swizzleInstance(userModel, @selector(awemeCount),     (IMP)lt_awemeCount);
            orig_avatarThumb    = lt_swizzleInstance(userModel, @selector(avatarThumb),    (IMP)lt_avatarThumb);
            orig_avatarMedium   = lt_swizzleInstance(userModel, @selector(avatarMedium),   (IMP)lt_avatarMedium);
            orig_avatarLarger   = lt_swizzleInstance(userModel, @selector(avatarLarger),   (IMP)lt_avatarLarger);
            class_addMethod(userModel, @selector(lt_spoofedAvatar), (IMP)lt_spoofedAvatar_imp, "@@:");
            LTLog(@"Hooked AWEUserModel");
        }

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

        // ── Fake logged-in session ────────────────────────────────────────────
        Class acc = NSClassFromString(@"AWEACCUserServiceImpl");
        if (acc) {
            o_acc_isLogin              = lt_swizzleInstance(acc, NSSelectorFromString(@"isLogin"),              (IMP)h_acc_isLogin);
            o_acc_isUserLogin          = lt_swizzleInstance(acc, NSSelectorFromString(@"isUserLogin"),          (IMP)h_acc_isUserLogin);
            o_acc_currentLoginUserModel= lt_swizzleInstance(acc, NSSelectorFromString(@"currentLoginUserModel"),(IMP)h_acc_currentLoginUserModel);
            LTLog(@"Hooked AWEACCUserServiceImpl login gate");
        } else {
            LTLog(@"WARNING: AWEACCUserServiceImpl not found");
        }

        Class hts = NSClassFromString(@"HTSAccountService");
        if (hts) {
            o_hts_isLogin           = lt_swizzleInstance(hts, NSSelectorFromString(@"isLogin"),           (IMP)h_hts_isLogin);
            o_hts_currentAccountUser= lt_swizzleInstance(hts, NSSelectorFromString(@"currentAccountUser"),(IMP)h_hts_currentAccountUser);
            LTLog(@"Hooked HTSAccountService login gate");
        }

        Class gec = NSClassFromString(@"GECUserServiceImpl");
        if (gec) {
            o_gec_isLogin          = lt_swizzleInstance(gec, NSSelectorFromString(@"isLogin"),          (IMP)h_gec_isLogin);
            o_gec_currentLoginUser = lt_swizzleInstance(gec, NSSelectorFromString(@"currentLoginUser"), (IMP)h_gec_currentLoginUser);
            LTLog(@"Hooked GECUserServiceImpl login gate");
        }

        Class bdx = NSClassFromString(@"BDAccountSessionXTTToken");
        if (bdx) {
            o_bdx_isLogin = lt_swizzleInstance(bdx, NSSelectorFromString(@"isLogin"), (IMP)h_bdx_isLogin);
            LTLog(@"Hooked BDAccountSessionXTTToken login gate");
        }

        // ── Block the New User Journey login step ─────────────────────────────
        Class nujLogin = NSClassFromString(@"TTKNUJLoginComponentProvider");
        if (nujLogin) {
            o_nujlogin_canRun = lt_swizzleInstance(nujLogin, NSSelectorFromString(@"canRun:context:"), (IMP)h_nujlogin_canRun);
            LTLog(@"Hooked TTKNUJLoginComponentProvider");
        } else {
            LTLog(@"WARNING: TTKNUJLoginComponentProvider not found");
        }

        Class onboard = NSClassFromString(@"TIKTOKOnboardingPresentHelper");
        if (onboard) {
            o_onboard_present = lt_swizzleInstance(onboard, NSSelectorFromString(@"present"), (IMP)h_onboard_present);
            LTLog(@"Hooked TIKTOKOnboardingPresentHelper");
        }

        LTLog(@"Larptok init complete");
    });
}
