#import "TouchShieldView.h"

@implementation TouchShieldView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        // Multiple touches and exclusive touch so a palm rest is absorbed as one
        // gestalt instead of being passed around.
        self.multipleTouchEnabled = YES;
        self.exclusiveTouch = YES;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

        // Three fingers, two seconds: deliberate enough that a palm resting on the
        // paper cannot trigger it, and possible with no hardware input at all.
        UILongPressGestureRecognizer *fallback =
            [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                          action:@selector(fallbackHold:)];
        fallback.numberOfTouchesRequired = 3;
        fallback.minimumPressDuration = 2.0;
        fallback.cancelsTouchesInView = NO;
        [self addGestureRecognizer:fallback];
    }
    return self;
}

- (void)fallbackHold:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateBegan) {
        return;
    }
    NSLog(@"[TraceLock] three-finger hold: falling back to unlock");
    if (self.fallbackUnlockHandler != nil) {
        self.fallbackUnlockHandler();
    }
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha < 0.01 || !self.userInteractionEnabled) {
        return nil;
    }
    // Claim every point inside the shield, even points where no subview exists.
    return CGRectContainsPoint(self.bounds, point) ? self : nil;
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {}
- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {}
- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {}
- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {}

@end
