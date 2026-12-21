#import <UIKit/UIKit.h>
#import "AppDelegate.h"

// TEMPORARY, DO NOT SHIP: an iOS 9.0 class, used to prove from CI that the
// -Wunguarded-availability flag reaches this compilation. Remove after the run.
static void tlAvailabilityExperiment(void) {
    UIStackView *stack = [[UIStackView alloc] init];
    (void)stack;
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
