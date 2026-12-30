#import <UIKit/UIKit.h>
#include <signal.h>

#if !TARGET_OS_SIMULATOR
#error "Fixture must only be built for the iOS Simulator"
#endif

// No Telegram frameworks, accounts, network or real app data in this fixture.
@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        raise(SIGABRT);
    });
    return YES;
}
@end

// As in Telegram, a scene with an alternate app delegate does no regular app setup.
@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    if (![UIApplication.sharedApplication.delegate isKindOfClass:AppDelegate.class]) return;
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController = [UIViewController new];
    [self.window makeKeyAndVisible];
}
@end
