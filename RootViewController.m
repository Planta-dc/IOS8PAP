#import "RootViewController.h"

#import "HelpViewController.h"
#import "TouchShieldView.h"
#import "TraceImageView.h"
#import "VolumeWatcher.h"
#import "WebPImage.h"

#import <QuartzCore/QuartzCore.h>
#import <math.h>

#pragma mark - Constants

typedef NS_ENUM(NSInteger, TLMode) {
    TLModeAdjust = 0,
    TLModeLocked
};

static NSString *const kDefaultsImagePathKey = @"TLImagePath";
static NSString *const kDefaultsTransformKey = @"TLPhotoTransform";

static const CGFloat kToolbarHeight = 100.0;
static const CGFloat kToolbarPadding = 8.0;
static const CGFloat kButtonRowHeight = 38.0;

/// Unlock requests inside this window after locking are ignored, so setting the
/// device down or bumping it while positioning the paper cannot unlock it.
static const NSTimeInterval kUnlockGuardDuration = 1.5;

/// Two shake callbacks that close together are one shake.
static const NSTimeInterval kShakeDebounce = 0.6;

static const CGFloat kMinPhotoScale = 0.2;
static const CGFloat kMaxPhotoScale = 10.0;

#pragma mark -

@interface RootViewController () <UIGestureRecognizerDelegate,
                                   UIImagePickerControllerDelegate,
                                   UINavigationControllerDelegate,
                                   VolumeWatcherDelegate>

@property (nonatomic, assign) TLMode mode;

@property (nonatomic, strong) TraceImageView *traceImageView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) TouchShieldView *touchShield;

@property (nonatomic, strong) UIView *toolbarView;
@property (nonatomic, strong) UIScrollView *buttonStrip;
@property (nonatomic, strong) NSMutableArray *toolbarButtons;
@property (nonatomic, strong) UISlider *brightnessSlider;
@property (nonatomic, strong) UISlider *contrastSlider;
@property (nonatomic, strong) UISlider *opacitySlider;
@property (nonatomic, strong) UILabel *brightnessLabel;
@property (nonatomic, strong) UILabel *contrastLabel;
@property (nonatomic, strong) UILabel *opacityLabel;
@property (nonatomic, strong) UIButton *lockButton;

@property (nonatomic, strong) VolumeWatcher *volumeWatcher;

// Gesture session: one base transform is captured when the first recognizer of a
// multi-touch gesture begins, and pan/pinch/rotation all compose onto it.
@property (nonatomic, assign) BOOL gestureSessionActive;
@property (nonatomic, assign) CGAffineTransform sessionBaseTransform;
@property (nonatomic, assign) CGFloat sessionScale;
@property (nonatomic, assign) CGFloat sessionRotation;
@property (nonatomic, assign) CGPoint sessionTranslation;

// Lock bookkeeping.
@property (nonatomic, assign) CFTimeInterval lockTime;
@property (nonatomic, assign) CGFloat savedBrightness;
@property (nonatomic, assign) BOOL brightnessOverridden;
@property (nonatomic, assign) UIInterfaceOrientation lockedOrientation;
@property (nonatomic, assign) CFTimeInterval lastShakeTime;

// Persistence.
@property (nonatomic, copy) NSString *savedImagePath;
@property (nonatomic, assign) BOOL didClampRestoredTransform;

@end

@implementation RootViewController

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor blackColor];
    _mode = TLModeAdjust;
    _toolbarButtons = [NSMutableArray array];

    [self buildImageView];
    [self buildToolbar];
    [self setupGestureRecognizers];
    [self registerNotifications];
    [self restoreSavedPhoto];

    self.emptyLabel.hidden = (self.traceImageView.sourceImage != nil);
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self clampRestoredTransformIfNeeded];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutContent];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];

    // Never leave the device at maximum brightness or with the idle timer off.
    if (self.brightnessOverridden) {
        [UIScreen mainScreen].brightness = self.savedBrightness;
    }
    [UIApplication sharedApplication].idleTimerDisabled = NO;
}

#pragma mark - Building the interface

- (void)buildImageView {
    self.traceImageView = [[TraceImageView alloc] initWithFrame:CGRectZero];
    self.traceImageView.backgroundColor = [UIColor blackColor];
    self.traceImageView.userInteractionEnabled = YES;
    self.traceImageView.multipleTouchEnabled = YES;
    [self.view addSubview:self.traceImageView];

    self.emptyLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.emptyLabel.text =
        NSLocalizedString(@"Tap Open to choose a photo.\n\nDrag to move, pinch to zoom, "
                          @"twist with two fingers to rotate.", nil);
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    self.emptyLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1.0];
    self.emptyLabel.userInteractionEnabled = NO;
    [self.view addSubview:self.emptyLabel];
}

- (void)buildToolbar {
    self.toolbarView = [[UIView alloc] initWithFrame:CGRectZero];
    self.toolbarView.backgroundColor = [UIColor colorWithWhite:0.13 alpha:1.0];
    self.toolbarView.clipsToBounds = YES;
    [self.view addSubview:self.toolbarView];

    self.buttonStrip = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.buttonStrip.showsHorizontalScrollIndicator = NO;
    self.buttonStrip.showsVerticalScrollIndicator = NO;
    self.buttonStrip.alwaysBounceHorizontal = YES;
    [self.toolbarView addSubview:self.buttonStrip];

    [self addToolbarButtonWithTitle:NSLocalizedString(@"Open", nil)
                                 action:@selector(openPhotoTapped:)
                            highlighted:NO];
    [self addToolbarButtonWithTitle:NSLocalizedString(@"Rotate 90°", nil)
                                 action:@selector(rotateTapped:)
                            highlighted:NO];
    [self addToolbarButtonWithTitle:NSLocalizedString(@"Flip H", nil)
                                 action:@selector(flipHorizontalTapped:)
                            highlighted:NO];
    [self addToolbarButtonWithTitle:NSLocalizedString(@"Flip V", nil)
                                 action:@selector(flipVerticalTapped:)
                            highlighted:NO];
    [self addToolbarButtonWithTitle:NSLocalizedString(@"Reset", nil)
                                 action:@selector(resetTapped:)
                            highlighted:NO];
    [self addToolbarButtonWithTitle:NSLocalizedString(@"Help", nil)
                                 action:@selector(helpTapped:)
                            highlighted:NO];
    self.lockButton = [self addToolbarButtonWithTitle:NSLocalizedString(@"Lock", nil)
                                               action:@selector(lockTapped:)
                                          highlighted:YES];

    self.brightnessLabel = [self addSliderLabel:NSLocalizedString(@"Brightness", nil)];
    self.brightnessSlider = [self addSliderWithMin:-1.0 max:1.0 value:0.0 action:@selector(brightnessChanged:)];
    self.contrastLabel = [self addSliderLabel:NSLocalizedString(@"Contrast", nil)];
    self.contrastSlider = [self addSliderWithMin:-1.0 max:1.0 value:0.0 action:@selector(contrastChanged:)];
    self.opacityLabel = [self addSliderLabel:NSLocalizedString(@"Opacity", nil)];
    self.opacitySlider = [self addSliderWithMin:0.1 max:1.0 value:1.0 action:@selector(opacityChanged:)];
}

- (UIButton *)addToolbarButtonWithTitle:(NSString *)title
                                 action:(SEL)action
                            highlighted:(BOOL)highlighted {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont boldSystemFontOfSize:14.0];
    [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    button.backgroundColor = highlighted ? [UIColor colorWithRed:0.16 green:0.62 blue:0.34 alpha:1.0]
                                         : [UIColor colorWithWhite:1.0 alpha:0.14];
    button.layer.cornerRadius = 7.0;
    button.contentEdgeInsets = UIEdgeInsetsMake(0.0, 12.0, 0.0, 12.0);
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.buttonStrip addSubview:button];
    [self.toolbarButtons addObject:button];
    return button;
}

- (UILabel *)addSliderLabel:(NSString *)text {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text;
    label.font = [UIFont systemFontOfSize:10.0];
    label.textColor = [UIColor colorWithWhite:0.72 alpha:1.0];
    label.textAlignment = NSTextAlignmentCenter;
    label.adjustsFontSizeToFitWidth = YES;
    label.backgroundColor = [UIColor clearColor];
    [self.toolbarView addSubview:label];
    return label;
}

- (UISlider *)addSliderWithMin:(CGFloat)min
                           max:(CGFloat)max
                         value:(CGFloat)value
                        action:(SEL)action {
    UISlider *slider = [[UISlider alloc] initWithFrame:CGRectZero];
    slider.minimumValue = (float)min;
    slider.maximumValue = (float)max;
    slider.value = (float)value;
    slider.minimumTrackTintColor = [UIColor colorWithWhite:0.85 alpha:1.0];
    slider.maximumTrackTintColor = [UIColor colorWithWhite:1.0 alpha:0.22];
    [slider addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    [slider addTarget:self
               action:@selector(sliderTouchEnded:)
     forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.toolbarView addSubview:slider];
    return slider;
}

#pragma mark - Layout

- (void)layoutContent {
    CGRect bounds = self.view.bounds;
    CGFloat top = self.topLayoutGuide.length;
    CGFloat bottom = self.bottomLayoutGuide.length;
    CGFloat toolbarHeight = (self.mode == TLModeLocked) ? 0.0 : kToolbarHeight;

    CGFloat galleryHeight = MAX(0.0, CGRectGetHeight(bounds) - top - bottom - toolbarHeight);
    self.traceImageView.frame = CGRectMake(0.0, top, CGRectGetWidth(bounds), galleryHeight);
    self.emptyLabel.frame = CGRectInset(self.traceImageView.frame, 28.0, 28.0);

    self.toolbarView.frame = CGRectMake(0.0,
                                        CGRectGetMaxY(self.traceImageView.frame),
                                        CGRectGetWidth(bounds),
                                        toolbarHeight + bottom);

    [self layoutToolbarContents];

    if (self.touchShield != nil) {
        self.touchShield.frame = self.view.bounds;
        [self.view bringSubviewToFront:self.touchShield];
    }
}

- (void)layoutToolbarContents {
    CGFloat width = CGRectGetWidth(self.toolbarView.bounds);
    if (width <= 0.0) {
        return;
    }

    // Row 1: horizontally scrolling buttons, because seven buttons plus labels do
    // not fit across a 320pt iPhone in portrait.
    self.buttonStrip.frame = CGRectMake(0.0, kToolbarPadding, width, kButtonRowHeight);
    CGFloat x = kToolbarPadding;
    for (UIButton *button in self.toolbarButtons) {
        CGSize fitted = [button intrinsicContentSize];
        CGFloat buttonWidth = MAX(64.0, ceil(fitted.width) + 8.0);
        button.frame = CGRectMake(x, 0.0, buttonWidth, kButtonRowHeight);
        x += buttonWidth + kToolbarPadding;
    }
    self.buttonStrip.contentSize = CGSizeMake(x, kButtonRowHeight);

    // Row 2: brightness, contrast and opacity share one row of three columns.
    CGFloat sliderTop = kToolbarPadding + kButtonRowHeight + 6.0;
    CGFloat columnWidth = (width - (kToolbarPadding * 4.0)) / 3.0;
    CGFloat columnX = kToolbarPadding;

    NSArray *labels = @[self.brightnessLabel, self.contrastLabel, self.opacityLabel];
    NSArray *sliders = @[self.brightnessSlider, self.contrastSlider, self.opacitySlider];
    for (NSUInteger index = 0; index < sliders.count; index++) {
        UILabel *label = (UILabel *)labels[index];
        label.frame = CGRectMake(columnX, sliderTop, columnWidth, 12.0);
        UISlider *slider = (UISlider *)sliders[index];
        slider.frame = CGRectMake(columnX, sliderTop + 14.0, columnWidth, 26.0);
        columnX += columnWidth + kToolbarPadding;
    }
}

#pragma mark - Gestures

- (void)setupGestureRecognizers {
    UIPanGestureRecognizer *pan =
        [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    // Two fingers max: a resting palm adds a third contact and is then ignored.
    pan.maximumNumberOfTouches = 2;
    pan.delegate = self;
    [self.traceImageView addGestureRecognizer:pan];

    UIPinchGestureRecognizer *pinch =
        [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handlePinch:)];
    pinch.delegate = self;
    [self.traceImageView addGestureRecognizer:pinch];

    UIRotationGestureRecognizer *rotation =
        [[UIRotationGestureRecognizer alloc] initWithTarget:self action:@selector(handleRotation:)];
    rotation.delegate = self;
    [self.traceImageView addGestureRecognizer:rotation];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    // Pan + pinch + rotate must all be able to run at once for a natural feel.
    return YES;
}

- (void)handlePan:(UIPanGestureRecognizer *)recognizer {
    switch (recognizer.state) {
        case UIGestureRecognizerStateBegan:
            [self beginGestureSessionIfNeeded];
            break;
        case UIGestureRecognizerStateChanged:
            [self beginGestureSessionIfNeeded];
            self.sessionTranslation = [recognizer translationInView:self.view];
            [self applyGestureSessionTransform];
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            [self endGestureSessionIfNoRecognizerActive];
            break;
        default:
            break;
    }
}

- (void)handlePinch:(UIPinchGestureRecognizer *)recognizer {
    switch (recognizer.state) {
        case UIGestureRecognizerStateBegan:
            [self beginGestureSessionIfNeeded];
            break;
        case UIGestureRecognizerStateChanged: {
            [self beginGestureSessionIfNeeded];
            CGFloat baseScale = [self scaleOfTransform:self.sessionBaseTransform];
            CGFloat desired = baseScale * recognizer.scale;
            desired = MAX(kMinPhotoScale, MIN(kMaxPhotoScale, desired));
            self.sessionScale = desired / baseScale;
            [self applyGestureSessionTransform];
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            [self endGestureSessionIfNoRecognizerActive];
            break;
        default:
            break;
    }
}

- (void)handleRotation:(UIRotationGestureRecognizer *)recognizer {
    switch (recognizer.state) {
        case UIGestureRecognizerStateBegan:
            [self beginGestureSessionIfNeeded];
            break;
        case UIGestureRecognizerStateChanged:
            [self beginGestureSessionIfNeeded];
            self.sessionRotation = recognizer.rotation;
            [self applyGestureSessionTransform];
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            [self endGestureSessionIfNoRecognizerActive];
            break;
        default:
            break;
    }
}

- (void)beginGestureSessionIfNeeded {
    if (self.gestureSessionActive || self.mode == TLModeLocked) {
        return;
    }
    self.gestureSessionActive = YES;
    self.sessionBaseTransform = self.traceImageView.photoTransform;
    self.sessionScale = 1.0;
    self.sessionRotation = 0.0;
    self.sessionTranslation = CGPointZero;
}

- (void)endGestureSessionIfNoRecognizerActive {
    for (UIGestureRecognizer *recognizer in self.traceImageView.gestureRecognizers) {
        if (recognizer.state == UIGestureRecognizerStateBegan ||
            recognizer.state == UIGestureRecognizerStateChanged) {
            return;
        }
    }
    if (!self.gestureSessionActive) {
        return;
    }
    self.gestureSessionActive = NO;
    [self persistState];
}

- (void)applyGestureSessionTransform {
    // Compose left to right: the existing transform first, then this session's
    // scale and rotation about the photo's centre, then the drag in screen space.
    CGAffineTransform transform = self.sessionBaseTransform;
    transform = CGAffineTransformConcat(transform,
                                        CGAffineTransformMakeScale(self.sessionScale, self.sessionScale));
    transform = CGAffineTransformConcat(transform,
                                        CGAffineTransformMakeRotation(self.sessionRotation));
    transform = CGAffineTransformConcat(transform,
                                        CGAffineTransformMakeTranslation(self.sessionTranslation.x,
                                                                         self.sessionTranslation.y));
    self.traceImageView.photoTransform = transform;
}

- (CGFloat)scaleOfTransform:(CGAffineTransform)transform {
    CGFloat scale = hypot(transform.a, transform.b);
    return (scale > 0.0001) ? scale : 1.0;
}

#pragma mark - Toolbar actions

- (void)rotateTapped:(id)sender {
    // Rotation is appended last so it turns the photo as it currently sits.
    self.traceImageView.photoTransform =
        CGAffineTransformConcat(self.traceImageView.photoTransform,
                                CGAffineTransformMakeRotation((CGFloat)M_PI_2));
    [self.traceImageView scaleDownToFitIfNeeded];
    [self persistState];
}

- (void)flipHorizontalTapped:(id)sender {
    // The flip goes first so it mirrors the photo content, not the whole layout.
    self.traceImageView.photoTransform =
        CGAffineTransformConcat(CGAffineTransformMakeScale(-1.0, 1.0),
                                self.traceImageView.photoTransform);
    [self persistState];
}

- (void)flipVerticalTapped:(id)sender {
    self.traceImageView.photoTransform =
        CGAffineTransformConcat(CGAffineTransformMakeScale(1.0, -1.0),
                                self.traceImageView.photoTransform);
    [self persistState];
}

- (void)resetTapped:(id)sender {
    [self.traceImageView resetAdjustments];
    self.brightnessSlider.value = 0.0;
    self.contrastSlider.value = 0.0;
    self.opacitySlider.value = 1.0;
    self.gestureSessionActive = NO;
    [self persistState];
}

- (void)brightnessChanged:(UISlider *)sender {
    self.traceImageView.brightness = sender.value;
}

- (void)contrastChanged:(UISlider *)sender {
    self.traceImageView.contrast = sender.value;
}

- (void)opacityChanged:(UISlider *)sender {
    self.traceImageView.photoOpacity = sender.value;
}

- (void)sliderTouchEnded:(id)sender {
    [self persistState];
}

- (void)helpTapped:(id)sender {
    HelpViewController *help = [[HelpViewController alloc] init];
    help.modalTransitionStyle = UIModalTransitionStyleCoverVertical;
    help.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:help animated:YES completion:nil];
}

- (void)lockTapped:(id)sender {
    if (self.mode == TLModeLocked) {
        // Should be unreachable: the toolbar is hidden and non-interactive while
        // locked. Logged rather than silently ignored, because a stray press here
        // would mean the interface and the state machine disagree.
        NSLog(@"[TraceLock] Lock pressed while already locked; ignoring");
        return;
    }
    [self enterLockMode];
}

#pragma mark - Photos

- (void)openPhotoTapped:(id)sender {
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary]) {
        [self presentMessageWithTitle:NSLocalizedString(@"No photo library", nil)
                              message:NSLocalizedString(@"This device does not expose a photo library.", nil)];
        return;
    }

    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.allowsEditing = NO;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker
didFinishPickingMediaWithInfo:(NSDictionary *)info {
    UIImage *image = info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:^{
        [self adoptImage:image];
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)adoptImage:(UIImage *)image {
    if (image == nil) {
        return;
    }

    [self.traceImageView loadImage:image];
    self.traceImageView.photoTransform = CGAffineTransformIdentity;
    [self.traceImageView resetAdjustments];

    self.brightnessSlider.value = 0.0;
    self.contrastSlider.value = 0.0;
    self.opacitySlider.value = 1.0;

    self.emptyLabel.hidden = YES;
    [self writeImageToDocuments:self.traceImageView.sourceImage];
    [self persistState];
}

#pragma mark - Files handed over by other apps

- (void)openImageData:(NSData *)data {
    if (data.length == 0) {
        [self presentMessageWithTitle:NSLocalizedString(@"Nothing to open", nil)
                              message:NSLocalizedString(@"That file was empty.", nil)];
        return;
    }

    // Decoding a large WebP is real work, so it happens on a background queue and
    // the UI is only touched on the main thread, once there is a result.
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        BOOL isWebP = [WebPImage isWebPData:data];
        UIImage *decoded = nil;
        if (isWebP) {
            decoded = [WebPImage imageWithWebPData:data];
        }
        if (decoded == nil) {
            // Not WebP, or nothing to decode it with: let UIKit try, which covers
            // everything the photo library would have offered.
            decoded = [UIImage imageWithData:data];
        }
        BOOL decoderMissing = (decoded == nil && isWebP && ![WebPImage isAvailable]);

        dispatch_async(dispatch_get_main_queue(), ^{
            if (decoded == nil) {
                if (decoderMissing) {
                    [self presentMessageWithTitle:NSLocalizedString(@"WebP not supported", nil)
                                          message:NSLocalizedString(@"This build was compiled without the bundled WebP decoder.", nil)];
                } else {
                    [self presentMessageWithTitle:NSLocalizedString(@"Could not open that file", nil)
                                          message:NSLocalizedString(@"TraceLock reads JPEG, PNG, GIF, TIFF and BMP, plus WebP. A corrupt or truncated file cannot be read.", nil)];
                }
                return;
            }

            if (self.mode == TLModeLocked) {
                [self exitLockMode];
            }
            [self adoptImage:decoded];
        });
    });
}

#pragma mark - Persistence

- (BOOL)writeImageToDocuments:(UIImage *)image {
    if (image == nil) {
        return NO;
    }

    NSArray *directories = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,
                                                              NSUserDomainMask,
                                                              YES);
    NSString *documents = [directories firstObject];
    if (documents == nil) {
        return NO;
    }

    NSString *path = [documents stringByAppendingPathComponent:@"tracelock-photo.jpg"];
    NSData *data = UIImageJPEGRepresentation(image, 0.92);
    if (data == nil) {
        return NO;
    }

    BOOL written = [data writeToFile:path atomically:YES];
    if (written) {
        self.savedImagePath = path;
    }
    return written;
}

- (void)restoreSavedPhoto {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *path = [defaults stringForKey:kDefaultsImagePathKey];

    if (path.length == 0) {
        // First launch: nothing saved, so the empty label stays visible and the
        // user picks their own photo.
        return;
    }

    UIImage *image = [UIImage imageWithContentsOfFile:path];
    if (image == nil) {
        // The file was deleted since it was saved; fall back to the empty state.
        return;
    }
    self.savedImagePath = path;

    [self.traceImageView loadImage:image];

    NSString *transformString = [defaults stringForKey:kDefaultsTransformKey];
    if (transformString.length > 0) {
        self.traceImageView.photoTransform = CGAffineTransformFromString(transformString);
    }
}

- (void)persistState {
    if (self.traceImageView.sourceImage == nil) {
        return;
    }

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:NSStringFromCGAffineTransform(self.traceImageView.photoTransform)
                 forKey:kDefaultsTransformKey];
    if (self.savedImagePath.length > 0) {
        [defaults setObject:self.savedImagePath forKey:kDefaultsImagePathKey];
    }
    [defaults synchronize];
}

- (void)clampRestoredTransformIfNeeded {
    if (self.didClampRestoredTransform) {
        return;
    }
    self.didClampRestoredTransform = YES;

    if (self.traceImageView.sourceImage == nil) {
        return;
    }

    CGFloat scale = [self.traceImageView currentScale];
    CGFloat clamped = MAX(kMinPhotoScale, MIN(kMaxPhotoScale, scale));
    if (fabs(clamped - scale) > 0.0001) {
        self.traceImageView.photoTransform =
            CGAffineTransformConcat(self.traceImageView.photoTransform,
                                    CGAffineTransformMakeScale(clamped / scale, clamped / scale));
    }
    [self.traceImageView scaleDownToFitIfNeeded];
}

#pragma mark - Lock mode

- (void)enterLockMode {
    if (self.mode == TLModeLocked) {
        return;
    }
    if (self.traceImageView.sourceImage == nil) {
        [self presentMessageWithTitle:NSLocalizedString(@"Nothing to lock", nil)
                              message:NSLocalizedString(@"Open a photo before locking the screen.", nil)];
        return;
    }

    [self persistState];

    self.mode = TLModeLocked;
    self.lockTime = CACurrentMediaTime();

    // Freeze the interface orientation at whatever it is right now.
    self.lockedOrientation = [self currentInterfaceOrientation];
    [UIViewController attemptRotationToDeviceOrientation];

    // Nothing on the image may react to touch from here on.
    for (UIGestureRecognizer *recognizer in self.traceImageView.gestureRecognizers) {
        recognizer.enabled = NO;
    }
    self.traceImageView.userInteractionEnabled = NO;
    self.gestureSessionActive = NO;

    // Full-screen, touch-swallowing shield above everything.
    if (self.touchShield == nil) {
        self.touchShield = [[TouchShieldView alloc] initWithFrame:self.view.bounds];
    }
    [self.view addSubview:self.touchShield];
    self.touchShield.frame = self.view.bounds;
    [self.view bringSubviewToFront:self.touchShield];
    // Last resort, for when neither shake nor the volume buttons can be heard:
    // three fingers held for two seconds. Nothing is drawn, so the locked screen
    // looks exactly as it did, but a device that has lost both inputs can still
    // be got out of lock mode without force-quitting the app.
    __weak RootViewController *weakSelf = self;
    self.touchShield.fallbackUnlockHandler = ^{
        [weakSelf requestUnlockFromUserGesture];
    };

    // Maximum brightness for tracing, with the previous value kept for later.
    self.savedBrightness = [UIScreen mainScreen].brightness;
    self.brightnessOverridden = YES;
    [UIScreen mainScreen].brightness = 1.0;

    [UIApplication sharedApplication].idleTimerDisabled = YES;

    self.toolbarView.userInteractionEnabled = NO;
    [UIView animateWithDuration:0.25 animations:^{
        // Inside the animation block so the status bar fades out with the toolbar.
        [self setNeedsStatusBarAppearanceUpdate];
        self.toolbarView.alpha = 0.0;
        [self layoutContent];
    } completion:^(BOOL finished) {
        // The screen can sleep in the middle of this fade, which leaves the
        // animation unfinished: pin the end state rather than trusting it.
        if (self.mode == TLModeLocked) {
            self.toolbarView.alpha = 0.0;
        }
    }];

    // Shake-to-unlock needs us in the responder chain.
    [self becomeFirstResponder];

    // Volume buttons: park the volume in the middle so either button works.
    self.volumeWatcher = [[VolumeWatcher alloc] init];
    self.volumeWatcher.delegate = self;
    if (![self.volumeWatcher start]) {
        NSLog(@"[TraceLock] volume watcher unavailable; shake is the only unlock gesture");
    }
}

- (void)exitLockMode {
    if (self.mode != TLModeLocked) {
        return;
    }

    self.mode = TLModeAdjust;

    [self.touchShield removeFromSuperview];
    self.touchShield = nil;

    for (UIGestureRecognizer *recognizer in self.traceImageView.gestureRecognizers) {
        recognizer.enabled = YES;
    }
    self.traceImageView.userInteractionEnabled = YES;

    [self restoreBrightnessIfNeeded];
    self.brightnessOverridden = NO;

    [UIApplication sharedApplication].idleTimerDisabled = NO;

    if (self.volumeWatcher != nil) {
        self.volumeWatcher.delegate = nil;
        [self.volumeWatcher stop];
        self.volumeWatcher = nil;
    }

    [self resignFirstResponder];
    [UIViewController attemptRotationToDeviceOrientation];

    self.toolbarView.userInteractionEnabled = YES;
    [UIView animateWithDuration:0.25 animations:^{
        [self setNeedsStatusBarAppearanceUpdate];
        self.toolbarView.alpha = 1.0;
        [self layoutContent];
    } completion:^(BOOL finished) {
        if (self.mode != TLModeLocked) {
            self.toolbarView.alpha = 1.0;
        }
    }];

    [self persistState];
}

- (void)restoreBrightnessIfNeeded {
    if (!self.brightnessOverridden) {
        return;
    }
    [UIScreen mainScreen].brightness = self.savedBrightness;
}

- (void)requestUnlockFromUserGesture {
    if (self.mode != TLModeLocked) {
        return;
    }
    if (CACurrentMediaTime() - self.lockTime < kUnlockGuardDuration) {
        return;
    }
    [self exitLockMode];
}

#pragma mark - Unlock inputs

- (BOOL)canBecomeFirstResponder {
    return YES;
}

- (void)motionBegan:(UIEventSubtype)motion withEvent:(UIEvent *)event {
    if (motion != UIEventSubtypeMotionShake) {
        [super motionBegan:motion withEvent:event];
        return;
    }
    [self handleShake];
}

- (void)motionEnded:(UIEventSubtype)motion withEvent:(UIEvent *)event {
    if (motion != UIEventSubtypeMotionShake) {
        [super motionEnded:motion withEvent:event];
        return;
    }
    [self handleShake];
}

- (void)motionCancelled:(UIEventSubtype)motion withEvent:(UIEvent *)event {
    if (motion != UIEventSubtypeMotionShake) {
        [super motionCancelled:motion withEvent:event];
    }
}

- (void)handleShake {
    if (self.mode != TLModeLocked) {
        return;
    }
    CFTimeInterval now = CACurrentMediaTime();
    if (now - self.lastShakeTime < kShakeDebounce) {
        return;
    }
    self.lastShakeTime = now;
    [self requestUnlockFromUserGesture];
}

- (void)volumeWatcherDidDetectVolumeChange:(VolumeWatcher *)watcher {
    [self requestUnlockFromUserGesture];
}

#pragma mark - Notifications

- (void)registerNotifications {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(applicationWillResignActive:)
                   name:UIApplicationWillResignActiveNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(applicationDidEnterBackground:)
                   name:UIApplicationDidEnterBackgroundNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(applicationWillTerminate:)
                   name:UIApplicationWillTerminateNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(applicationDidBecomeActive:)
                   name:UIApplicationDidBecomeActiveNotification
                 object:nil];
}

- (void)applicationWillResignActive:(NSNotification *)notification {
    // Leaving the foreground for any reason (call, lock button, app switcher)
    // must not leave the panel at maximum brightness.
    [self restoreBrightnessIfNeeded];
    [self persistState];
}

- (void)applicationDidEnterBackground:(NSNotification *)notification {
    [self restoreBrightnessIfNeeded];
    [self persistState];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [self restoreBrightnessIfNeeded];
    [self persistState];
}

- (void)applicationDidBecomeActive:(NSNotification *)notification {
    [self reconcileStateAfterResume];
}

#pragma mark - Coming back from sleep or the background

// Both unlock inputs are armed once, in enterLockMode: the view controller becomes
// first responder (shake) and a VolumeWatcher starts an audio session (buttons).
// Sleeping the device takes both away — the responder chain is torn down and iOS
// deactivates the audio session — so waking up in lock mode used to leave a screen
// that could not be unlocked at all. Everything here is about re-establishing those
// two inputs and forcing the interface back into a known state, because a fade
// interrupted by sleep does not necessarily finish.

- (void)reconcileStateAfterResume {
    if (self.mode == TLModeLocked) {
        [self reassertLockedState];
    } else {
        [self reassertAdjustState];
    }
}

- (void)reassertLockedState {
    if (self.brightnessOverridden) {
        [UIScreen mainScreen].brightness = 1.0;
    }
    [UIApplication sharedApplication].idleTimerDisabled = YES;

    if (self.touchShield == nil) {
        self.touchShield = [[TouchShieldView alloc] initWithFrame:self.view.bounds];
        __weak RootViewController *weakSelf = self;
        self.touchShield.fallbackUnlockHandler = ^{
            [weakSelf requestUnlockFromUserGesture];
        };
    }
    if (self.touchShield.superview != self.view) {
        [self.view addSubview:self.touchShield];
    }
    self.touchShield.frame = self.view.bounds;
    self.touchShield.hidden = NO;
    self.touchShield.alpha = 1.0;
    self.touchShield.userInteractionEnabled = YES;
    [self.view bringSubviewToFront:self.touchShield];

    self.traceImageView.userInteractionEnabled = NO;
    for (UIGestureRecognizer *recognizer in self.traceImageView.gestureRecognizers) {
        recognizer.enabled = NO;
    }

    self.toolbarView.userInteractionEnabled = NO;
    [UIView performWithoutAnimation:^{
        self.toolbarView.alpha = 0.0;
        [self setNeedsStatusBarAppearanceUpdate];
        [self layoutContent];
    }];

    [self becomeFirstResponder];
    [self restartVolumeWatcher];

    // Picking the phone up off a table shakes it; that must not unlock the screen
    // on its own, so the guard window starts again from here.
    self.lockTime = CACurrentMediaTime();
}

- (void)reassertAdjustState {
    if (self.touchShield != nil) {
        [self.touchShield removeFromSuperview];
        self.touchShield = nil;
    }

    self.traceImageView.userInteractionEnabled = YES;
    for (UIGestureRecognizer *recognizer in self.traceImageView.gestureRecognizers) {
        recognizer.enabled = YES;
    }

    self.toolbarView.userInteractionEnabled = YES;
    [UIView performWithoutAnimation:^{
        self.toolbarView.alpha = 1.0;
        [self setNeedsStatusBarAppearanceUpdate];
        [self layoutContent];
    }];

    [self restoreBrightnessIfNeeded];
    self.brightnessOverridden = NO;
    [UIApplication sharedApplication].idleTimerDisabled = NO;

    [self.volumeWatcher stop];
    self.volumeWatcher = nil;
}

/// A fresh watcher, not a restarted one: after sleep the old one may be observing
/// an MPVolumeView that the system has already replaced.
- (void)restartVolumeWatcher {
    self.volumeWatcher.delegate = nil;
    [self.volumeWatcher stop];
    self.volumeWatcher = nil;

    VolumeWatcher *watcher = [[VolumeWatcher alloc] init];
    watcher.delegate = self;
    if (![watcher start]) {
        NSLog(@"[TraceLock] volume watcher could not be re-armed after resuming; "
              @"shake or the three-finger hold still unlock");
        return;
    }
    self.volumeWatcher = watcher;
}

#pragma mark - Orientation and status bar

- (BOOL)prefersStatusBarHidden {
    return self.mode == TLModeLocked;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

// -interfaceOrientation is deprecated from iOS 8 and -statusBarOrientation from
// iOS 13, and the iOS 13 replacement (UIWindowScene) does not exist in the 9.3 SDK
// this project may be compiled against. The status bar orientation is still the
// accurate value on every iOS 8-12 device, so read that and silence the warning
// locally rather than depending on an API that is missing from the older SDKs.
- (UIInterfaceOrientation)currentInterfaceOrientation {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [[UIApplication sharedApplication] statusBarOrientation];
#pragma clang diagnostic pop
}

- (BOOL)shouldAutorotate {
    // Rotation is allowed while adjusting, frozen once locked.
    return self.mode == TLModeAdjust;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    if (self.mode == TLModeLocked) {
        return [self maskForOrientation:self.lockedOrientation];
    }
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
        return UIInterfaceOrientationMaskAll;
    }
    return UIInterfaceOrientationMaskAllButUpsideDown;
}

- (UIInterfaceOrientationMask)maskForOrientation:(UIInterfaceOrientation)orientation {
    switch (orientation) {
        case UIInterfaceOrientationPortraitUpsideDown:
            return UIInterfaceOrientationMaskPortraitUpsideDown;
        case UIInterfaceOrientationLandscapeLeft:
            return UIInterfaceOrientationMaskLandscapeLeft;
        case UIInterfaceOrientationLandscapeRight:
            return UIInterfaceOrientationMaskLandscapeRight;
        case UIInterfaceOrientationPortrait:
        default:
            return UIInterfaceOrientationMaskPortrait;
    }
}

#pragma mark - Helpers

- (void)presentMessageWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert =
        [UIAlertController alertControllerWithTitle:title
                                            message:message
                                     preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                             style:UIAlertActionStyleDefault
                                           handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
