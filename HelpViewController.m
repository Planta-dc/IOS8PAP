#import "HelpViewController.h"

#import <QuartzCore/QuartzCore.h>
#import <math.h>

static const CGFloat kHelpMargin = 20.0;
static const CGFloat kHelpButtonHeight = 46.0;

@interface HelpViewController ()
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) NSMutableArray *contentLabels;
@property (nonatomic, strong) UIButton *doneButton;
@end

@implementation HelpViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor colorWithWhite:0.09 alpha:1.0];
    _contentLabels = [NSMutableArray array];

    self.scrollView = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.scrollView.alwaysBounceVertical = YES;
    self.scrollView.backgroundColor = [UIColor clearColor];
    [self.view addSubview:self.scrollView];

    self.doneButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.doneButton setTitle:@"Done" forState:UIControlStateNormal];
    self.doneButton.titleLabel.font = [UIFont boldSystemFontOfSize:17.0];
    [self.doneButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.doneButton.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.16];
    self.doneButton.layer.cornerRadius = 8.0;
    [self.doneButton addTarget:self
                        action:@selector(doneTapped:)
              forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.doneButton];

    [self addHeading:@"Tracing with the lock"];
    [self addBody:@"Open a photo, then drag, pinch and rotate it until it sits where you "
                  @"want it on the screen. Tap Lock and the app raises the screen to full "
                  @"brightness, hides its controls, and stops responding to touch. Lay the "
                  @"paper on the glass and trace the lines you can see through it."];

    [self addHeading:@"Getting out of the lock"];
    [self addBody:@"Touch is disabled, so there are two ways out: shake the device, or press "
                  @"either volume button. Both are ignored for the first 1.5 seconds after "
                  @"locking, so setting the device down cannot unlock it by accident. The "
                  @"volume the device had before locking is restored when you unlock."];

    [self addHeading:@"A true touch lock: Guided Access"];
    [self addBody:@"Shake and volume presses still work while locked, and an app cannot turn "
                  @"those off. For a hardware-level lock, use iOS Guided Access:\n\n"
                  @"1. Settings > General > Accessibility > Guided Access.\n"
                  @"2. Turn Guided Access on and set a passcode.\n"
                  @"3. Open TraceLock, position the photo, and tap Lock.\n"
                  @"4. Triple-click the Home button and tap Start.\n"
                  @"5. To stop touches entirely, triple-click again, then turn Touch off "
                  @"under Options and resume."];

    [self addHeading:@"What TraceLock cannot do"];
    [self addBody:@"The Home and Sleep/Wake buttons cannot be intercepted by any app. "
                  @"Notification Center and Control Center edge swipes cannot be fully "
                  @"blocked on iOS 8 — with the status bar hidden the first swipe usually "
                  @"just reveals a grabber. Four and five finger iPad multitasking gestures "
                  @"also belong to the system. Guided Access is what removes all of these."];
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

#pragma mark - Content

- (void)addHeading:(NSString *)text {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text;
    label.font = [UIFont boldSystemFontOfSize:16.0];
    label.textColor = [UIColor whiteColor];
    label.numberOfLines = 0;
    label.backgroundColor = [UIColor clearColor];
    [self.scrollView addSubview:label];
    [self.contentLabels addObject:label];
}

- (void)addBody:(NSString *)text {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text;
    label.font = [UIFont systemFontOfSize:14.0];
    label.textColor = [UIColor colorWithWhite:0.82 alpha:1.0];
    label.numberOfLines = 0;
    label.backgroundColor = [UIColor clearColor];
    [self.scrollView addSubview:label];
    [self.contentLabels addObject:label];
}

#pragma mark - Layout

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    CGRect bounds = self.view.bounds;
    CGFloat width = CGRectGetWidth(bounds);
    CGFloat contentWidth = MAX(0.0, width - (kHelpMargin * 2.0));

    CGFloat buttonY = CGRectGetHeight(bounds) - kHelpButtonHeight - kHelpMargin;
    self.doneButton.frame = CGRectMake(kHelpMargin, buttonY, contentWidth, kHelpButtonHeight);
    self.scrollView.frame = CGRectMake(0.0, 0.0, width, MAX(0.0, buttonY - 8.0));

    CGFloat y = 24.0;
    BOOL previousWasHeading = NO;
    for (UILabel *label in self.contentLabels) {
        if (previousWasHeading) {
            y += 4.0;
        }
        CGSize fitted = [label sizeThatFits:CGSizeMake(contentWidth, CGFLOAT_MAX)];
        label.frame = CGRectMake(kHelpMargin, y, contentWidth, ceil(fitted.height));
        y = CGRectGetMaxY(label.frame) + 14.0;
        previousWasHeading = (label.font.pointSize >= 16.0);
    }

    self.scrollView.contentSize = CGSizeMake(width, y + 12.0);
}

#pragma mark - Actions

- (void)doneTapped:(id)sender {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
