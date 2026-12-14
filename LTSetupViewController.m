#import "LTSetupViewController.h"
#import "LTManager.h"

// ─── helpers ──────────────────────────────────────────────────────────────────

static NSString *fmt_count(long long n) {
    if (n >= 1000000) return [NSString stringWithFormat:@"%.1fM", n / 1000000.0];
    if (n >= 1000)    return [NSString stringWithFormat:@"%.1fK", n / 1000.0];
    return [NSString stringWithFormat:@"%lld", n];
}

// ─── Username entry ───────────────────────────────────────────────────────────

@interface LTUsernameEntryVC : UIViewController <UITextFieldDelegate>
@property(nonatomic, copy) void (^onUserData)(NSDictionary *);
@end

@implementation LTUsernameEntryVC {
    UITextField *_field;
    UIButton    *_btn;
    UIActivityIndicatorView *_spinner;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    self.title = @"Larptok";

    UILabel *lbl = [UILabel new];
    lbl.text = @"Enter a TikTok username to larp as:";
    lbl.textColor = UIColor.whiteColor;
    lbl.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    lbl.textAlignment = NSTextAlignmentCenter;
    lbl.numberOfLines = 0;
    lbl.translatesAutoresizingMaskIntoConstraints = NO;

    _field = [UITextField new];
    _field.placeholder = @"@username";
    _field.placeholderText = nil;
    _field.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:@"@username"
        attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:0.5 alpha:1]}];
    _field.textColor = UIColor.whiteColor;
    _field.font = [UIFont systemFontOfSize:18];
    _field.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1];
    _field.layer.cornerRadius = 10;
    _field.textAlignment = NSTextAlignmentCenter;
    _field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _field.autocorrectionType = UITextAutocorrectionTypeNo;
    _field.keyboardType = UIKeyboardTypeTwitter;
    _field.returnKeyType = UIReturnKeyGo;
    _field.delegate = self;
    _field.translatesAutoresizingMaskIntoConstraints = NO;

    _btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_btn setTitle:@"Look up" forState:UIControlStateNormal];
    _btn.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    [_btn setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    _btn.backgroundColor = [UIColor colorWithRed:0.93 green:0.11 blue:0.14 alpha:1];
    _btn.layer.cornerRadius = 12;
    _btn.translatesAutoresizingMaskIntoConstraints = NO;
    [_btn addTarget:self action:@selector(lookup) forControlEvents:UIControlEventTouchUpInside];

    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _spinner.color = UIColor.whiteColor;
    _spinner.hidesWhenStopped = YES;
    _spinner.translatesAutoresizingMaskIntoConstraints = NO;

    [self.view addSubview:lbl];
    [self.view addSubview:_field];
    [self.view addSubview:_btn];
    [self.view addSubview:_spinner];

    [NSLayoutConstraint activateConstraints:@[
        [lbl.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [lbl.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:60],
        [lbl.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:30],
        [lbl.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-30],

        [_field.topAnchor constraintEqualToAnchor:lbl.bottomAnchor constant:24],
        [_field.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:30],
        [_field.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-30],
        [_field.heightAnchor constraintEqualToConstant:52],

        [_btn.topAnchor constraintEqualToAnchor:_field.bottomAnchor constant:20],
        [_btn.leadingAnchor constraintEqualToAnchor:_field.leadingAnchor],
        [_btn.trailingAnchor constraintEqualToAnchor:_field.trailingAnchor],
        [_btn.heightAnchor constraintEqualToConstant:52],

        [_spinner.topAnchor constraintEqualToAnchor:_btn.bottomAnchor constant:30],
        [_spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
    ]];
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf { [self lookup]; return YES; }

- (void)setLoading:(BOOL)on {
    _btn.enabled = !on;
    on ? [_spinner startAnimating] : [_spinner stopAnimating];
}

- (void)lookup {
    NSString *raw = [_field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if ([raw hasPrefix:@"@"]) raw = [raw substringFromIndex:1];
    if (!raw.length) return;
    [_field resignFirstResponder];
    [self setLoading:YES];

    // Fetch profile page → parse __UNIVERSAL_DATA_FOR_REHYDRATION__ JSON
    NSString *urlStr = [NSString stringWithFormat:@"https://www.tiktok.com/@%@", raw];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]];
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
         forHTTPHeaderField:@"User-Agent"];

    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSDictionary *result = nil;
        if (d && !e) result = [self parseUserHTML:d username:raw];

        dispatch_async(dispatch_get_main_queue(), ^{
            [self setLoading:NO];
            if (!result) {
                [self showError:@"Could not find that account. Check the username and try again."];
                return;
            }
            LTConfirmVC *confirm = [LTConfirmVC new];
            confirm.userData = result;
            confirm.onConfirm = self.onUserData;
            [self.navigationController pushViewController:confirm animated:YES];
        });
    }] resume];
}

- (NSDictionary *)parseUserHTML:(NSData *)data username:(NSString *)user {
    NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!html) return nil;

    // Extract JSON blob
    NSRange r = [html rangeOfString:@"__UNIVERSAL_DATA_FOR_REHYDRATION__"];
    if (r.location == NSNotFound) return nil;
    NSString *sub = [html substringFromIndex:r.location];
    NSRange eq = [sub rangeOfString:@"="];
    if (eq.location == NSNotFound) return nil;
    NSString *rest = [sub substringFromIndex:eq.location + 1];
    // find matching brace
    NSUInteger braceCount = 0, start = NSNotFound;
    for (NSUInteger i = 0; i < rest.length; i++) {
        unichar c = [rest characterAtIndex:i];
        if (c == '{') { if (start == NSNotFound) start = i; braceCount++; }
        else if (c == '}') { if (--braceCount == 0) { rest = [rest substringWithRange:NSMakeRange(start, i - start + 1)]; break; } }
    }
    NSData *jd = [rest dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *root = [NSJSONSerialization JSONObjectWithData:jd options:0 error:nil];
    if (!root) return nil;

    // Navigate: __DEFAULT_SCOPE__ → webapp.user-detail → userInfo → user
    NSDictionary *scope = root[@"__DEFAULT_SCOPE__"];
    NSDictionary *detail = scope[@"webapp.user-detail"];
    NSDictionary *userInfo = detail[@"userInfo"];
    NSDictionary *u = userInfo[@"user"];
    NSDictionary *stats = userInfo[@"stats"];
    if (!u) return nil;

    NSString *nickname = u[@"nickname"] ?: user;
    NSString *avatar   = u[@"avatarLarger"] ?: u[@"avatarMedium"] ?: u[@"avatarThumb"] ?: @"";
    NSString *bio      = u[@"signature"] ?: @"";

    long long followers  = [stats[@"followerCount"]  longLongValue];
    long long following  = [stats[@"followingCount"] longLongValue];
    long long likes      = [stats[@"heartCount"]     longLongValue];
    long long videos     = [stats[@"videoCount"]     longLongValue];

    return @{
        @"username":   user,
        @"nickname":   nickname,
        @"bio":        bio,
        @"avatarURL":  avatar,
        @"followers":  @(followers),
        @"following":  @(following),
        @"likes":      @(likes),
        @"videoCount": @(videos),
    };
}

- (void)showError:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Oops"
                                                               message:msg
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end

// ─── Confirm screen ───────────────────────────────────────────────────────────

@interface LTConfirmVC : UIViewController
@property(nonatomic, strong) NSDictionary *userData;
@property(nonatomic, copy)   void (^onConfirm)(NSDictionary *);
@end

@implementation LTConfirmVC {
    UIImageView *_avatar;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    self.title = @"Is this you?";

    NSDictionary *d = self.userData;

    // avatar
    _avatar = [UIImageView new];
    _avatar.contentMode = UIViewContentModeScaleAspectFill;
    _avatar.clipsToBounds = YES;
    _avatar.layer.cornerRadius = 55;
    _avatar.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1];
    _avatar.translatesAutoresizingMaskIntoConstraints = NO;

    if ([d[@"avatarURL"] length]) {
        NSURL *url = [NSURL URLWithString:d[@"avatarURL"]];
        [[[NSURLSession sharedSession] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *r, NSError *e) {
            if (!data) return;
            UIImage *img = [UIImage imageWithData:data];
            if (!img) return;
            dispatch_async(dispatch_get_main_queue(), ^{ self->_avatar.image = img; });
        }] resume];
    }

    // name label
    UILabel *name = [UILabel new];
    name.text = d[@"nickname"];
    name.textColor = UIColor.whiteColor;
    name.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    name.textAlignment = NSTextAlignmentCenter;
    name.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *handle = [UILabel new];
    handle.text = [NSString stringWithFormat:@"@%@", d[@"username"]];
    handle.textColor = [UIColor colorWithWhite:0.6 alpha:1];
    handle.font = [UIFont systemFontOfSize:15];
    handle.textAlignment = NSTextAlignmentCenter;
    handle.translatesAutoresizingMaskIntoConstraints = NO;

    // bio
    UILabel *bio = [UILabel new];
    bio.text = d[@"bio"];
    bio.textColor = [UIColor colorWithWhite:0.75 alpha:1];
    bio.font = [UIFont systemFontOfSize:13];
    bio.textAlignment = NSTextAlignmentCenter;
    bio.numberOfLines = 3;
    bio.translatesAutoresizingMaskIntoConstraints = NO;

    // stats row
    UIStackView *stats = [self statsRowWith:d];
    stats.translatesAutoresizingMaskIntoConstraints = NO;

    // buttons
    UIButton *confirm = [UIButton buttonWithType:UIButtonTypeSystem];
    [confirm setTitle:@"Yes, that's me" forState:UIControlStateNormal];
    [confirm setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    confirm.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    confirm.backgroundColor = [UIColor colorWithRed:0.93 green:0.11 blue:0.14 alpha:1];
    confirm.layer.cornerRadius = 12;
    confirm.translatesAutoresizingMaskIntoConstraints = NO;
    [confirm addTarget:self action:@selector(confirmed) forControlEvents:UIControlEventTouchUpInside];

    UIButton *back = [UIButton buttonWithType:UIButtonTypeSystem];
    [back setTitle:@"Not me, go back" forState:UIControlStateNormal];
    [back setTitleColor:[UIColor colorWithWhite:0.5 alpha:1] forState:UIControlStateNormal];
    back.translatesAutoresizingMaskIntoConstraints = NO;
    [back addTarget:self action:@selector(goBack) forControlEvents:UIControlEventTouchUpInside];

    for (UIView *v in @[_avatar, name, handle, bio, stats, confirm, back])
        [self.view addSubview:v];

    [NSLayoutConstraint activateConstraints:@[
        [_avatar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:30],
        [_avatar.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_avatar.widthAnchor constraintEqualToConstant:110],
        [_avatar.heightAnchor constraintEqualToConstant:110],

        [name.topAnchor constraintEqualToAnchor:_avatar.bottomAnchor constant:16],
        [name.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [name.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [name.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],

        [handle.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:4],
        [handle.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],

        [bio.topAnchor constraintEqualToAnchor:handle.bottomAnchor constant:10],
        [bio.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:30],
        [bio.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-30],

        [stats.topAnchor constraintEqualToAnchor:bio.bottomAnchor constant:20],
        [stats.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [stats.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],

        [confirm.topAnchor constraintEqualToAnchor:stats.bottomAnchor constant:30],
        [confirm.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:30],
        [confirm.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-30],
        [confirm.heightAnchor constraintEqualToConstant:52],

        [back.topAnchor constraintEqualToAnchor:confirm.bottomAnchor constant:14],
        [back.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
    ]];
}

- (UIStackView *)statsRowWith:(NSDictionary *)d {
    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionFillEqually;
    row.spacing = 8;

    for (NSArray *pair in @[
        @[fmt_count([d[@"following"]  longLongValue]), @"Following"],
        @[fmt_count([d[@"followers"]  longLongValue]), @"Followers"],
        @[fmt_count([d[@"likes"]      longLongValue]), @"Likes"],
        @[fmt_count([d[@"videoCount"] longLongValue]), @"Videos"],
    ]) {
        UIView *cell = [UIView new];
        cell.backgroundColor = [UIColor colorWithWhite:0.1 alpha:1];
        cell.layer.cornerRadius = 8;

        UILabel *num = [UILabel new];
        num.text = pair[0];
        num.textColor = UIColor.whiteColor;
        num.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
        num.textAlignment = NSTextAlignmentCenter;
        num.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *lbl = [UILabel new];
        lbl.text = pair[1];
        lbl.textColor = [UIColor colorWithWhite:0.55 alpha:1];
        lbl.font = [UIFont systemFontOfSize:11];
        lbl.textAlignment = NSTextAlignmentCenter;
        lbl.translatesAutoresizingMaskIntoConstraints = NO;

        [cell addSubview:num]; [cell addSubview:lbl];
        [NSLayoutConstraint activateConstraints:@[
            [num.topAnchor constraintEqualToAnchor:cell.topAnchor constant:10],
            [num.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:4],
            [num.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-4],
            [lbl.topAnchor constraintEqualToAnchor:num.bottomAnchor constant:2],
            [lbl.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:4],
            [lbl.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-4],
            [lbl.bottomAnchor constraintEqualToAnchor:cell.bottomAnchor constant:-10],
        ]];
        [row addArrangedSubview:cell];
    }
    return row;
}

- (void)confirmed {
    NSDictionary *d = self.userData;
    [[LTManager shared] saveUserData:d];

    // pre-cache avatar
    NSString *url = d[@"avatarURL"];
    if (url.length) {
        [[[NSURLSession sharedSession] dataTaskWithURL:[NSURL URLWithString:url]
            completionHandler:^(NSData *data, NSURLResponse *r, NSError *e) {
                if (data) [LTManager shared].spoofedAvatarImage = [UIImage imageWithData:data];
            }] resume];
    }
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
    if (self.onConfirm) self.onConfirm(d);
}

- (void)goBack { [self.navigationController popViewControllerAnimated:YES]; }

@end

// ─── Nav shell ────────────────────────────────────────────────────────────────

@implementation LTSetupViewController

+ (instancetype)presentFromViewController:(UIViewController *)parent onComplete:(void(^)(void))block {
    LTUsernameEntryVC *entry = [LTUsernameEntryVC new];
    LTSetupViewController *nav = [[LTSetupViewController alloc] initWithRootViewController:entry];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    nav.navigationBar.barStyle = UIBarStyleBlack;
    nav.navigationBar.translucent = NO;
    nav.navigationBar.barTintColor = UIColor.blackColor;
    nav.navigationBar.tintColor = [UIColor colorWithRed:0.93 green:0.11 blue:0.14 alpha:1];

    entry.onUserData = ^(NSDictionary *d) {
        if (block) block();
    };
    nav.onComplete = block;
    [parent presentViewController:nav animated:YES completion:nil];
    return nav;
}

@end
