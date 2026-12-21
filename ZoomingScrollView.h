#import <UIKit/UIKit.h>

/**
 One page of the photo gallery.

 A scroll view that owns a single image view and implements pinch-to-zoom plus
 double-tap zoom. The image is fitted to the page bounds on the first layout pass
 and again whenever the page is resized (device rotation), so the page never ends
 up showing an image that is smaller than the screen.
 */
@interface ZoomingScrollView : UIScrollView

- (instancetype)initWithImage:(UIImage *)image;

/// The view that draws the image, and the view that zooming scales.
@property (nonatomic, strong, readonly) UIImageView *imageView;

/// Re-fits the image to the current bounds on the next layout pass.
- (void)resetZoomToFit;

@end
