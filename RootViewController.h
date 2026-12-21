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

/// Opens bytes handed over by another app ("Open in TraceLock"), which is the only
/// way a WebP can reach the app: the photo library never offers one. Decoding
/// happens on a background queue and the result goes through the ordinary
/// `adoptImage:` path, so it is stored as JPEG like every other photo.
///
/// Returns immediately: decoding runs on a background queue and the outcome is
/// reported by a message if the data cannot be read.
- (void)openImageData:(NSData *)data;

@end
