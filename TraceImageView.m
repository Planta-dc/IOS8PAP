#import "TraceImageView.h"

#import <CoreImage/CoreImage.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

/// Longest edge kept when a photo is imported. Comfortably larger than any
/// iOS 8 screen in points, so 1:1 zoom still looks sharp, but small enough that
/// a Core Image pass per slider tick stays interactive.
static const CGFloat kMaxImportedDimension = 2400.0;

/// Coalescing window for filter re-renders while a slider is dragged.
static const NSTimeInterval kFilterRenderDelay = 0.03;

static CGSize TLFitSize(CGSize content, CGSize container) {
    if (content.width <= 0.0 || content.height <= 0.0) {
        return CGSizeZero;
    }
    if (container.width <= 0.0 || container.height <= 0.0) {
        return CGSizeZero;
    }
    CGFloat scale = MIN(container.width / content.width, container.height / content.height);
    return CGSizeMake(floor(content.width * scale), floor(content.height * scale));
}

@interface TraceImageView ()
@property (nonatomic, strong, readwrite) UIImage *sourceImage;
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) CIContext *ciContext;
@end

@implementation TraceImageView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = YES;
        _photoTransform = CGAffineTransformIdentity;
        _photoOpacity = 1.0;
        _brightness = 0.0;
        _contrast = 0.0;

        _imageView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _imageView.contentMode = UIViewContentModeScaleAspectFit;
        _imageView.backgroundColor = [UIColor clearColor];
        _imageView.userInteractionEnabled = NO;
        [self addSubview:_imageView];
    }
    return self;
}

#pragma mark - Image

- (void)loadImage:(UIImage *)image {
    if (image == nil) {
        self.sourceImage = nil;
        self.imageView.image = nil;
        [self setNeedsLayout];
        return;
    }

    UIImage *prepared = [self preparedImageFromImage:image];
    self.sourceImage = prepared;
    self.imageView.image = prepared;
    [self setNeedsLayout];

    // Keep whatever brightness/contrast is on the sliders applied to the new photo.
    if (fabs(self.brightness) > 0.005 || fabs(self.contrast) > 0.005) {
        [self renderFilteredImage];
    }
}

/**
 Redraws the image through a bitmap context. That single step does three useful
 things on iOS 8: it bakes the EXIF orientation into the pixels (so every later
 stage can assume "up"), it drops the colour profile surprises of camera JPEGs,
 and it downscales so a 12 megapixel import does not sit in memory at full size.
 */
- (UIImage *)preparedImageFromImage:(UIImage *)image {
    CGSize size = image.size;
    if (size.width <= 0.0 || size.height <= 0.0) {
        return image;
    }

    CGFloat longest = MAX(size.width, size.height);
    CGFloat ratio = (longest > kMaxImportedDimension) ? (kMaxImportedDimension / longest) : 1.0;
    CGSize target = CGSizeMake(floor(size.width * ratio), floor(size.height * ratio));
    if (target.width < 1.0 || target.height < 1.0) {
        return image;
    }

    UIGraphicsBeginImageContextWithOptions(target, NO, 1.0);
    [image drawInRect:CGRectMake(0.0, 0.0, target.width, target.height)];
    UIImage *prepared = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    return (prepared != nil) ? prepared : image;
}

- (void)resetAdjustments {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(renderFilteredImage)
                                               object:nil];
    _brightness = 0.0;
    _contrast = 0.0;
    _photoOpacity = 1.0;
    _photoTransform = CGAffineTransformIdentity;

    self.imageView.image = self.sourceImage;
    self.imageView.transform = CGAffineTransformIdentity;
    self.imageView.alpha = 1.0;
    [self setNeedsLayout];
}

#pragma mark - Layout

- (void)layoutSubviews {
    [super layoutSubviews];

    if (self.sourceImage == nil) {
        return;
    }
    if (CGRectGetWidth(self.bounds) <= 0.0 || CGRectGetHeight(self.bounds) <= 0.0) {
        return;
    }

    CGSize fitted = TLFitSize(self.sourceImage.size, self.bounds.size);

    // bounds + center rather than frame: with a non-identity transform in place,
    // setting `frame` is undefined behaviour, while bounds/center stays sane.
    self.imageView.bounds = CGRectMake(0.0, 0.0, fitted.width, fitted.height);
    self.imageView.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    self.imageView.transform = self.photoTransform;
    self.imageView.alpha = self.photoOpacity;
}

#pragma mark - Adjustments

- (void)setPhotoTransform:(CGAffineTransform)photoTransform {
    _photoTransform = photoTransform;
    self.imageView.transform = photoTransform;
}

- (void)setPhotoOpacity:(CGFloat)photoOpacity {
    _photoOpacity = MAX(0.0, MIN(1.0, photoOpacity));
    self.imageView.alpha = _photoOpacity;
}

- (void)setBrightness:(CGFloat)brightness {
    _brightness = MAX(-1.0, MIN(1.0, brightness));
    [self scheduleFilterRender];
}

- (void)setContrast:(CGFloat)contrast {
    _contrast = MAX(-1.0, MIN(1.0, contrast));
    [self scheduleFilterRender];
}

- (CGFloat)currentScale {
    CGFloat scale = hypot(self.photoTransform.a, self.photoTransform.b);
    return (scale > 0.0001) ? scale : 1.0;
}

- (void)scaleDownToFitIfNeeded {
    if (self.sourceImage == nil) {
        return;
    }

    CGSize content = self.imageView.bounds.size;
    if (content.width <= 0.0 || content.height <= 0.0) {
        return;
    }

    // Bounding box of the transformed photo, measured about its anchor point.
    CGRect unit = CGRectMake(-content.width * 0.5,
                             -content.height * 0.5,
                             content.width,
                             content.height);
    CGRect box = CGRectApplyAffineTransform(unit, self.photoTransform);
    CGFloat boxWidth = CGRectGetWidth(box);
    CGFloat boxHeight = CGRectGetHeight(box);
    if (boxWidth <= 0.0 || boxHeight <= 0.0) {
        return;
    }

    CGFloat factor = MIN(1.0, MIN(CGRectGetWidth(self.bounds) / boxWidth,
                                  CGRectGetHeight(self.bounds) / boxHeight));
    if (factor >= 0.999) {
        return;
    }

    // Concat(existing, scale) applies the existing transform first, then scales
    // the result about the anchor point.
    self.photoTransform = CGAffineTransformConcat(self.photoTransform,
                                                  CGAffineTransformMakeScale(factor, factor));
}

#pragma mark - Brightness / contrast

- (void)scheduleFilterRender {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(renderFilteredImage)
                                               object:nil];
    [self performSelector:@selector(renderFilteredImage)
               withObject:nil
               afterDelay:kFilterRenderDelay];
}

- (void)renderFilteredImage {
    if (self.sourceImage == nil) {
        return;
    }
    self.imageView.image = [self filteredImageWithBrightness:self.brightness contrast:self.contrast];
}

- (UIImage *)filteredImageWithBrightness:(CGFloat)brightness contrast:(CGFloat)contrast {
    UIImage *source = self.sourceImage;
    if (source == nil) {
        return nil;
    }
    if (fabs(brightness) < 0.005 && fabs(contrast) < 0.005) {
        return source;
    }

    CIImage *input = [CIImage imageWithCGImage:source.CGImage];
    CIFilter *controls = [CIFilter filterWithName:@"CIColorControls"];
    if (controls == nil) {
        // CIColorControls has shipped since iOS 5; if it ever goes missing, show
        // the untouched photo instead of a blank screen.
        return source;
    }

    [controls setValue:input forKey:kCIInputImageKey];
    [controls setValue:@(brightness * 0.5) forKey:kCIInputBrightnessKey];
    [controls setValue:@(1.0 + (contrast * 0.8)) forKey:kCIInputContrastKey];

    CIImage *output = controls.outputImage;
    if (output == nil) {
        return source;
    }

    if (self.ciContext == nil) {
        self.ciContext = [CIContext contextWithOptions:nil];
    }

    CGImageRef rendered = [self.ciContext createCGImage:output fromRect:output.extent];
    if (rendered == NULL) {
        return source;
    }

    UIImage *filtered = [UIImage imageWithCGImage:rendered
                                            scale:source.scale
                                      orientation:UIImageOrientationUp];
    CGImageRelease(rendered);
    return filtered;
}

@end
