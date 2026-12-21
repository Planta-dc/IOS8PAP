#import "RootViewController.h"

@interface RootViewController ()
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *countLabel;
@property (nonatomic, strong) UIButton *tapButton;
@property (nonatomic, assign) NSInteger tapCount;
@end

@implementation RootViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.95 green:0.97 blue:1.0 alpha:1.0];
    self.tapCount = 0;

    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.titleLabel.text = @"Hello, iOS 8!";
    self.titleLabel.font = [UIFont boldSystemFontOfSize:28.0];
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.textColor = [UIColor colorWithRed:0.12 green:0.22 blue:0.38 alpha:1.0];
    [self.view addSubview:self.titleLabel];

    self.countLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.countLabel.text = @"Button taps: 0";
    self.countLabel.font = [UIFont systemFontOfSize:18.0];
    self.countLabel.textAlignment = NSTextAlignmentCenter;
    self.countLabel.textColor = [UIColor darkGrayColor];
    [self.view addSubview:self.countLabel];

    self.tapButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.tapButton setTitle:@"Tap me" forState:UIControlStateNormal];
    self.tapButton.titleLabel.font = [UIFont boldSystemFontOfSize:20.0];
    self.tapButton.backgroundColor = [UIColor colorWithRed:0.12 green:0.42 blue:0.82 alpha:1.0];
    [self.tapButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.tapButton.layer.cornerRadius = 8.0;
    [self.tapButton addTarget:self action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.tapButton];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    CGFloat width = self.view.bounds.size.width;
    CGFloat centerY = self.view.bounds.size.height * 0.45;
    self.titleLabel.frame = CGRectMake(20.0, centerY - 90.0, width - 40.0, 42.0);
    self.countLabel.frame = CGRectMake(20.0, centerY - 30.0, width - 40.0, 30.0);
    self.tapButton.frame = CGRectMake((width - 190.0) / 2.0, centerY + 25.0, 190.0, 50.0);
}

- (void)buttonTapped:(id)sender {
    self.tapCount += 1;
    self.countLabel.text = [NSString stringWithFormat:@"Button taps: %ld", (long)self.tapCount];
}

@end
