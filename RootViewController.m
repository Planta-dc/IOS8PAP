#import "RootViewController.h"
#import "ZoomingScrollView.h"

#import <math.h>

/// Height of the caption / page control strip below the gallery.
static const CGFloat kChromeHeight = 64.0;
static const CGFloat kChromeMargin = 12.0;
static const CGFloat kButtonWidth = 78.0;

@interface RootViewController () <UIScrollViewDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate>

@property (nonatomic, strong) UIScrollView *pagingScrollView;
@property (nonatomic, strong) UILabel *captionLabel;
@property (nonatomic, strong) UIPageControl *pageControl;
@property (nonatomic, strong) UIButton *libraryButton;
@property (nonatomic, strong) UILabel *emptyLabel;

@property (nonatomic, strong) NSMutableArray *images;
@property (nonatomic, strong) NSMutableArray *captions;
@property (nonatomic, strong) NSMutableArray *pages;

@property (nonatomic, assign) NSInteger currentPage;
@property (nonatomic, assign) CGSize lastPageSize;

@end

@implementation RootViewController

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor blackColor];
    // The gallery positions its own scrolling content; opt out of the automatic
    // inset that UINavigationController/status bar would otherwise apply.
    self.automaticallyAdjustsScrollViewInsets = NO;

    _images = [NSMutableArray array];
    _captions = [NSMutableArray array];
    _pages = [NSMutableArray array];
    _currentPage = 0;
    _lastPageSize = CGSizeZero;

    [self loadBundledImages];
    [self buildChrome];
    [self rebuildPages];
    [self updateChrome];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutChrome];
    [self layoutPages];
}

#pragma mark - Building the UI

- (void)buildChrome {
    self.pagingScrollView = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.pagingScrollView.pagingEnabled = YES;
    self.pagingScrollView.showsHorizontalScrollIndicator = NO;
    self.pagingScrollView.showsVerticalScrollIndicator = NO;
    self.pagingScrollView.backgroundColor = [UIColor blackColor];
    self.pagingScrollView.delegate = self;
    [self.view addSubview:self.pagingScrollView];

    self.captionLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.captionLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    self.captionLabel.textColor = [UIColor whiteColor];
    self.captionLabel.adjustsFontSizeToFitWidth = YES;
    self.captionLabel.minimumScaleFactor = 0.75;
    [self.view addSubview:self.captionLabel];

    self.pageControl = [[UIPageControl alloc] initWithFrame:CGRectZero];
    self.pageControl.hidesForSinglePage = YES;
    self.pageControl.pageIndicatorTintColor = [UIColor colorWithWhite:1.0 alpha:0.35];
    self.pageControl.currentPageIndicatorTintColor = [UIColor whiteColor];
    [self.pageControl addTarget:self
                         action:@selector(pageControlChanged:)
               forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.pageControl];

    self.libraryButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.libraryButton setTitle:@"Photos" forState:UIControlStateNormal];
    self.libraryButton.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    [self.libraryButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.libraryButton.layer.cornerRadius = 6.0;
    self.libraryButton.layer.borderWidth = 1.0;
    self.libraryButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.5].CGColor;
    [self.libraryButton addTarget:self
                           action:@selector(libraryButtonTapped:)
                 forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.libraryButton];

    self.emptyLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.emptyLabel.text = @"No images yet.\nTap Photos to pick one from your library.";
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    self.emptyLabel.textColor = [UIColor colorWithWhite:0.7 alpha:1.0];
    self.emptyLabel.hidden = YES;
    [self.view addSubview:self.emptyLabel];
}

#pragma mark - Images

- (void)loadBundledImages {
    // Files live in Resources/Images/ and Theos copies them into App.app/Images/.
    NSArray *fileNames = @[@"coast.jpg", @"lake.jpg", @"city.jpg"];
    for (NSString *fileName in fileNames) {
        UIImage *image = [self imageFromBundle:fileName];
        if (image == nil) {
            // A build that skipped tools/make-assets.sh still starts up: the
            // gallery simply begins empty and Photos still works.
            continue;
        }
        [self.images addObject:image];
        [self.captions addObject:[[fileName stringByDeletingPathExtension] capitalizedString]];
    }
}

- (UIImage *)imageFromBundle:(NSString *)fileName {
    NSBundle *bundle = [NSBundle mainBundle];

    NSString *path = [bundle pathForResource:fileName ofType:nil];
    if (path == nil) {
        path = [bundle pathForResource:[fileName stringByDeletingPathExtension]
                                ofType:[fileName pathExtension]
                           inDirectory:@"Images"];
    }
    if (path == nil) {
        return nil;
    }
    return [UIImage imageWithContentsOfFile:path];
}

- (void)rebuildPages {
    for (UIView *page in self.pages) {
        [page removeFromSuperview];
    }
    [self.pages removeAllObjects];

    for (UIImage *image in self.images) {
        ZoomingScrollView *page = [[ZoomingScrollView alloc] initWithImage:image];
        [self.pagingScrollView addSubview:page];
        [self.pages addObject:page];
    }

    // Force the next layout pass to re-fit every page against the new geometry.
    self.lastPageSize = CGSizeZero;
    [self.view setNeedsLayout];
}

- (void)addImage:(UIImage *)image caption:(NSString *)caption {
    if (image == nil) {
        return;
    }

    [self.images addObject:image];
    [self.captions addObject:(caption.length > 0 ? caption : @"Imported image")];
    [self rebuildPages];

    self.currentPage = (NSInteger)self.images.count - 1;
    [self layoutChrome];
    [self layoutPages];
    [self updateChrome];
}

#pragma mark - Layout

- (void)layoutChrome {
    CGRect bounds = self.view.bounds;
    CGFloat top = self.topLayoutGuide.length;
    CGFloat bottom = self.bottomLayoutGuide.length;
    CGFloat chromeY = CGRectGetHeight(bounds) - bottom - kChromeHeight;
    CGFloat width = CGRectGetWidth(bounds);

    self.pagingScrollView.frame = CGRectMake(0.0, top, width, MAX(0.0, chromeY - top));
    self.emptyLabel.frame = CGRectInset(self.pagingScrollView.frame, 24.0, 24.0);

    self.captionLabel.frame = CGRectMake(kChromeMargin,
                                         chromeY + 8.0,
                                         MAX(0.0, width - (kChromeMargin * 2.0) - kButtonWidth),
                                         24.0);
    self.libraryButton.frame = CGRectMake(width - kChromeMargin - kButtonWidth,
                                          chromeY + 6.0,
                                          kButtonWidth,
                                          28.0);
    self.pageControl.frame = CGRectMake(0.0, chromeY + 34.0, width, 26.0);
}

- (void)layoutPages {
    CGSize pageSize = self.pagingScrollView.bounds.size;
    if (pageSize.width <= 0.0 || pageSize.height <= 0.0) {
        return;
    }

    self.pagingScrollView.contentSize =
        CGSizeMake(pageSize.width * (CGFloat)self.pages.count, pageSize.height);

    BOOL sizeChanged = !CGSizeEqualToSize(pageSize, self.lastPageSize);
    self.lastPageSize = pageSize;

    [self.pages enumerateObjectsUsingBlock:^(UIView *page, NSUInteger index, BOOL *stop) {
        page.frame = CGRectMake(pageSize.width * (CGFloat)index, 0.0, pageSize.width, pageSize.height);
    }];

    if (sizeChanged) {
        for (ZoomingScrollView *page in self.pages) {
            [page resetZoomToFit];
        }
    }

    CGFloat targetX = pageSize.width * (CGFloat)self.currentPage;
    if (fabs(self.pagingScrollView.contentOffset.x - targetX) > 0.5) {
        self.pagingScrollView.contentOffset = CGPointMake(targetX, 0.0);
    }
}

#pragma mark - Paging

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView != self.pagingScrollView) {
        return;
    }

    CGFloat width = scrollView.bounds.size.width;
    if (width <= 0.0 || self.pages.count == 0) {
        return;
    }

    NSInteger page = (NSInteger)lround(scrollView.contentOffset.x / width);
    if (page < 0) {
        page = 0;
    }
    NSInteger lastPage = (NSInteger)self.pages.count - 1;
    if (page > lastPage) {
        page = lastPage;
    }

    if (page == self.currentPage) {
        return;
    }

    NSInteger previousPage = self.currentPage;
    self.currentPage = page;
    [self updateChrome];

    // Leaving a page zoomed in and swiping back to it is jarring; refit the page
    // the user just left.
    if (previousPage >= 0 && previousPage <= lastPage) {
        ZoomingScrollView *pageView = self.pages[(NSUInteger)previousPage];
        [pageView resetZoomToFit];
    }
}

- (void)pageControlChanged:(UIPageControl *)sender {
    NSInteger page = sender.currentPage;
    if (page < 0 || page >= (NSInteger)self.pages.count) {
        return;
    }
    CGFloat width = self.pagingScrollView.bounds.size.width;
    [self.pagingScrollView setContentOffset:CGPointMake(width * (CGFloat)page, 0.0) animated:YES];
}

- (void)updateChrome {
    NSUInteger count = self.images.count;

    self.emptyLabel.hidden = (count > 0);
    self.captionLabel.hidden = (count == 0);
    self.pageControl.hidden = (count <= 1);
    self.pageControl.numberOfPages = (NSInteger)count;

    if (count == 0) {
        self.currentPage = 0;
        self.captionLabel.text = nil;
        return;
    }

    if (self.currentPage < 0) {
        self.currentPage = 0;
    }
    if (self.currentPage >= (NSInteger)count) {
        self.currentPage = (NSInteger)count - 1;
    }

    self.pageControl.currentPage = self.currentPage;
    self.captionLabel.text = [NSString stringWithFormat:@"%@   %ld of %lu",
                              self.captions[(NSUInteger)self.currentPage],
                              (long)(self.currentPage + 1),
                              (unsigned long)count];
}

#pragma mark - Photo library

- (void)libraryButtonTapped:(id)sender {
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeSavedPhotosAlbum]) {
        [self presentMessageWithTitle:@"No photo library"
                              message:@"This device does not expose a photo library."];
        return;
    }

    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypeSavedPhotosAlbum;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker
didFinishPickingMediaWithInfo:(NSDictionary *)info {
    UIImage *image = info[UIImagePickerControllerOriginalImage];

    [picker dismissViewControllerAnimated:YES completion:^{
        [self addImage:image caption:@"From library"];
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - Helpers

- (void)presentMessageWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                  message:message
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK"
                                             style:UIAlertActionStyleDefault
                                           handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
