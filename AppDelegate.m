#import "AppDelegate.h"
#import "RootViewController.h"

@interface AppDelegate ()
/// Kept so files opened from another app have somewhere to go: the URL arrives
/// before or after launch, and either way it ends up in the same controller.
@property (nonatomic, strong) RootViewController *rootViewController;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    self.window.backgroundColor = [UIColor blackColor];

    self.rootViewController = [[RootViewController alloc] init];
    self.window.rootViewController = self.rootViewController;
    [self.window makeKeyAndVisible];

    // Launching *because* of a file — "Open in TraceLock" from Mail, Safari or the
    // Files app — hands the URL over in launchOptions rather than through openURL:.
    NSURL *launchedWith = launchOptions[UIApplicationLaunchOptionsURLKey];
    if (launchedWith != nil) {
        [self openFileURL:launchedWith];
    }
    return YES;
}

#pragma mark - Files from other applications

// iOS 8 path. Still implemented on newer systems for anything that still calls it.
- (BOOL)application:(UIApplication *)application
            openURL:(NSURL *)url
  sourceApplication:(NSString *)sourceApplication
         annotation:(id)annotation {
    [self openFileURL:url];
    return YES;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 90000
// iOS 9 and later call this one instead. Compiling it against an older SDK would
// leave it out, but the compile SDK here is 12.4.
- (BOOL)application:(UIApplication *)application
            openURL:(NSURL *)url
            options:(NSDictionary<UIApplicationOpenURLOptionsKey, id> *)options {
    [self openFileURL:url];
    return YES;
}
#endif

- (void)openFileURL:(NSURL *)url {
    if (url == nil || ![url isFileURL]) {
        return;
    }

    // Files handed over by other apps live outside our sandbox; without this the
    // read fails on anything that is not already world-readable.
    BOOL scoped = [url startAccessingSecurityScopedResource];

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSData *data = [NSData dataWithContentsOfURL:url];
        if (scoped) {
            [url stopAccessingSecurityScopedResource];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.rootViewController openImageData:data];
        });
    });
}

@end
