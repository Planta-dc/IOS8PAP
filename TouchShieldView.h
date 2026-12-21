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
@end
