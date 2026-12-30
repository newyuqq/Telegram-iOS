#import <UIKit/UIKit.h>
#import "Trace.h"

static NSString *report;
static NSString *tracePath;

// On the next launch bypass account initialization entirely. The existing SceneDelegate
// safely ignores a non-AppDelegate owner, including restored sessions on iOS 27.
@interface YGReportDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *reportWindow;
@end

@implementation YGReportDelegate
- (void)showReport:(NSNotification *)notice {
    if (self.reportWindow) return;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            ![scene.session.role isEqualToString:UIWindowSceneSessionRoleApplication]) continue;
        UIWindow *window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
        UIViewController *controller = [UIViewController new];
        UIView *view = controller.view;
        view.backgroundColor = UIColor.systemBackgroundColor;
        UITextView *body = [UITextView new];
        body.editable = NO;
        body.selectable = YES;
        body.textColor = UIColor.labelColor;
        body.font = [UIFont monospacedSystemFontOfSize:16 weight:UIFontWeightMedium];
        body.text = [NSString stringWithFormat:
            @"YuGram · Диагностика\n\n%@\n\n"
            @"Сделай скриншот этого кода. Он сохранён только на телефоне.\n\n"
            @"Чтобы снова открыть YuGram, смахни приложение в переключателе и запусти его ещё раз.",
            report];
        body.translatesAutoresizingMaskIntoConstraints = NO;
        [view addSubview:body];
        UILayoutGuide *safe = view.safeAreaLayoutGuide;
        [NSLayoutConstraint activateConstraints:@[
            [body.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
            [body.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
            [body.topAnchor constraintEqualToAnchor:safe.topAnchor constant:28],
            [body.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12]
        ]];
        window.rootViewController = controller;
        self.reportWindow = window;
        [window makeKeyAndVisible];
        [[NSFileManager defaultManager] removeItemAtPath:tracePath error:NULL];
        break;
    }
}
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    for (NSString *name in @[UISceneWillConnectNotification, UISceneDidActivateNotification,
                             UIApplicationDidBecomeActiveNotification]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(showReport:) name:name object:nil];
    }
    dispatch_async(dispatch_get_main_queue(), ^{ [self showReport:nil]; });
    return YES;
}
@end

static void watchLaunch(void) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    NSArray *events = @[UIApplicationDidFinishLaunchingNotification, UISceneWillConnectNotification,
                        UISceneDidActivateNotification, UISceneDidEnterBackgroundNotification];
    for (NSUInteger i = 0; i < events.count; i++) {
        [center addObserverForName:events[i] object:nil queue:nil usingBlock:^(NSNotification *note) {
            YGMarkStage(i == 3 ? 6 : (unsigned)i + 2);
            if (i == 2) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                    YGMarkStage(5);
                });
            }
        }];
    }
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        NSURL *cache = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
        tracePath = [[cache URLByAppendingPathComponent:@"YuGram-D1.launch"] path];
        if (tracePath) {
            report = YGReadReport(tracePath);
            if (report) return UIApplicationMain(argc, argv, nil, NSStringFromClass(YGReportDelegate.class));
            if (YGStartTrace(tracePath)) watchLaunch();
        }
        return UIApplicationMain(argc, argv, @"Application", @"AppDelegate");
    }
}
