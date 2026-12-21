#import <UIKit/UIKit.h>

/**
 The photo being traced.

 Owns an image view that is laid out aspect-fit inside this view, and exposes the
 four things the Adjust screen manipulates: a single CGAffineTransform (move,
 zoom, rotate, flip), an opacity, and brightness/contrast. All of the Core Image
 work lives in here so the view controller only deals with state.

 The transform is stored as a plain CGAffineTransform so it can be persisted with
 NSStringFromCGAffineTransform and restored verbatim.
 */
@interface TraceImageView : UIView

/// The upright, downscaled photo that all adjustments are derived from.
@property (nonatomic, strong, readonly) UIImage *sourceImage;

/// Transform applied on top of the aspect-fit layout. Identity when untouched.
@property (nonatomic, assign) CGAffineTransform photoTransform;

/// 0...1, applied to the photo only (the black backdrop stays opaque).
@property (nonatomic, assign) CGFloat photoOpacity;

/// -1...1, mapped onto CIColorControls. 0 means "leave the photo alone".
@property (nonatomic, assign) CGFloat brightness;
@property (nonatomic, assign) CGFloat contrast;

/// Normalises orientation, downscales, and shows `image`. Passing nil clears.
- (void)loadImage:(UIImage *)image;

/// Transform back to identity, brightness/contrast to 0, opacity to 1.
- (void)resetAdjustments;

/// Uniform scale currently baked into `photoTransform`.
- (CGFloat)currentScale;

/// Scales the photo down (never up) until its transformed bounding box fits this
/// view. Used after a 90 degree rotation, which can push a wide photo off-screen.
- (void)scaleDownToFitIfNeeded;

@end
