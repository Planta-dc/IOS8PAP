#import <UIKit/UIKit.h>

/**
 TraceLock's only screen.

 Two modes, driven by `TLMode`:

 * Adjust — the photo can be moved, pinched, rotated, flipped and faded, with a
   toolbar (defined in the .m) that also offers Open, Reset, Brightness,
   Contrast, Opacity, Help and Lock.
 * Locked — the screen goes to full brightness, the toolbar and status bar go
   away, every gesture recognizer is disabled, and a `TouchShieldView` swallows
   all input. The photo cannot move by a single pixel.

 All of the lock/unlock behaviour is in `enterLockMode` and `exitLockMode`; the
 rest of the class only reacts to the mode.
 */
@interface RootViewController : UIViewController
@end
