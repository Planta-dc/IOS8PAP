#import "ZoomingScrollView.h"

@interface ZoomingScrollView () <UIScrollViewDelegate>
@property (nonatomic, strong, readwrite) UIImageView *imageView;
@property (nonatomic, assign) BOOL needsFit;
@end

@implementation ZoomingScrollView

- (instancetype)initWithImage:(UIImage *)image {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.delegate = self;
        self.backgroundColor = [UIColor blackColor];
        self.showsHorizontalScrollIndicator = NO;
        self.showsVerticalScrollIndicator = NO;
        self.bouncesZoom = YES;
        self.decelerationRate = UIScrollViewDecelerationRateFast;
        self.alwaysBounceVertical = NO;
        self.alwaysBounceHorizontal = NO;

        _imageView = [[UIImageView alloc] initWithImage:image];
        _imageView.contentMode = UIViewContentModeScaleAspectFit;
        _imageView.userInteractionEnabled = NO;
        [self addSubview:_imageView];

        UITapGestureRecognizer *doubleTap =
            [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDoubleTap:)];
        doubleTap.numberOfTapsRequired = 2;
        [self addGestureRecognizer:doubleTap];

        _needsFit = YES;
    }
    return self;
}

#pragma mark - Layout

- (void)layoutSubviews {
    [super layoutSubviews];

    if (self.imageView.image == nil) {
        return;
    }
    if (CGRectGetWidth(self.bounds) <= 0.0 || CGRectGetHeight(self.bounds) <= 0.0) {
        return;
    }

    [self updateZoomLimits];

    if (self.needsFit) {
        self.needsFit = NO;
        self.zoomScale = self.minimumZoomScale;
        // Zooming normally recomputes contentSize for us. If the fit scale was
        // already in place the setter can no-op, which would leave a zero-sized
        // content area and an unusable page, so cover that case explicitly.
        if (self.contentSize.width <= 0.0 || self.contentSize.height <= 0.0) {
            CGSize imageSize = self.imageView.bounds.size;
            self.contentSize = CGSizeMake(imageSize.width * self.zoomScale,
                                          imageSize.height * self.zoomScale);
        }
        [self centerImage];
    }
}

- (void)updateZoomLimits {
    CGSize boundsSize = self.bounds.size;
    CGSize imageSize = self.imageView.image.size;
    if (imageSize.width <= 0.0 || imageSize.height <= 0.0) {
        return;
    }

    CGFloat fitScale = MIN(boundsSize.width / imageSize.width, boundsSize.height / imageSize.height);
    if (fitScale <= 0.0) {
        return;
    }

    // The fit scale is the floor, so a page can never be zoomed out past "image
    // fills the screen". The ceiling allows roughly a 1:1 pixel inspection.
    self.minimumZoomScale = fitScale;
    self.maximumZoomScale = MAX(fitScale * 4.0, 1.0);

    // Rotation can leave the current scale below the new floor, which would show
    // black bars. Re-applying the assignment is a no-op once it is in range.
    if (self.zoomScale < fitScale) {
        self.zoomScale = fitScale;
    }
}

- (void)centerImage {
    CGFloat horizontalSlack = MAX((CGRectGetWidth(self.bounds) - self.contentSize.width) * 0.5, 0.0);
    CGFloat verticalSlack = MAX((CGRectGetHeight(self.bounds) - self.contentSize.height) * 0.5, 0.0);
    self.imageView.center = CGPointMake((self.contentSize.width * 0.5) + horizontalSlack,
                                        (self.contentSize.height * 0.5) + verticalSlack);
}

- (void)resetZoomToFit {
    self.needsFit = YES;
    [self setNeedsLayout];
}

#pragma mark - UIScrollViewDelegate

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return self.imageView;
}

- (void)scrollViewDidZoom:(UIScrollView *)scrollView {
    [self centerImage];
}

#pragma mark - Double tap

- (void)handleDoubleTap:(UITapGestureRecognizer *)recognizer {
    if (self.minimumZoomScale <= 0.0) {
        return;
    }

    // Already zoomed in: the double tap backs out to the fitted scale.
    if (self.zoomScale > self.minimumZoomScale * 1.05) {
        [self setZoomScale:self.minimumZoomScale animated:YES];
        return;
    }

    CGFloat targetScale = MIN(self.maximumZoomScale, MAX(self.minimumZoomScale * 2.5, 1.0));
    if (targetScale <= 0.0) {
        return;
    }

    // Zoom around the tapped point rather than the center of the page.
    CGPoint location = [recognizer locationInView:self.imageView];
    CGFloat targetWidth = CGRectGetWidth(self.bounds) / targetScale;
    CGFloat targetHeight = CGRectGetHeight(self.bounds) / targetScale;
    CGRect target = CGRectMake(location.x - (targetWidth * 0.5),
                               location.y - (targetHeight * 0.5),
                               targetWidth,
                               targetHeight);
    [self zoomToRect:target animated:YES];
}

@end
