#import <UIKit/UIKit.h>

/**
 A transparent, full-screen view that swallows every touch while TraceLock is in
 locked mode.

 It exists so that "the image must not move for any touch input" is guaranteed by
 the view hierarchy rather than by careful gesture bookkeeping: touches land here
 and the handlers below do nothing, so neither the image view nor its gesture
 recognizers ever see them.
 */
@interface TouchShieldView : UIView

/// Called when three fingers are held for two seconds. A way out of lock mode that
/// needs neither the accelerometer nor the volume buttons, for the case where the
/// device has lost both (see the resume handling in RootViewController). It is
/// invisible: nothing is added to the screen, so the locked view is unchanged.
@property (nonatomic, copy) void (^fallbackUnlockHandler)(void);

@end
