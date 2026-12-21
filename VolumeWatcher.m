#import "VolumeWatcher.h"

#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#import <math.h>

static void *TLVolumeObserverContext = &TLVolumeObserverContext;

/// Volume the watcher parks the system at while locked, so presses in either
/// direction produce a change and can unlock.
static const float kParkedVolume = 0.5f;

/// KVO chatter right after we write the volume ourselves is our own doing.
static const NSTimeInterval kWriteSuppressionWindow = 0.4;

/// One physical press can produce several KVO callbacks; count it once.
static const NSTimeInterval kEventDebounce = 0.25;

@interface VolumeWatcher ()
@property (nonatomic, strong) MPVolumeView *volumeView;
@property (nonatomic, strong) UISlider *volumeSlider;
@property (nonatomic, assign, readwrite) float originalVolume;
@property (nonatomic, assign, readwrite) BOOL active;
@property (nonatomic, assign) float lastVolume;
@property (nonatomic, assign) CFTimeInterval lastEventTime;
@property (nonatomic, assign) BOOL suppressEvents;
@property (nonatomic, assign) BOOL observingSession;
@property (nonatomic, assign) BOOL observingSlider;
@property (nonatomic, assign) BOOL observingInterruptions;
@end

@implementation VolumeWatcher

- (instancetype)init {
    self = [super init];
    if (self) {
        _originalVolume = 0.5f;
        _lastVolume = 0.5f;
    }
    return self;
}

- (void)dealloc {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [self endObserving];
}

#pragma mark - Lifecycle

- (BOOL)start {
    if (self.active) {
        return YES;
    }

    AVAudioSession *session = [AVAudioSession sharedInstance];
    NSError *error = nil;

    // Ambient: mixable, obeys the ring/silent switch, and does not stop whatever
    // music is already playing. We only need the session so that outputVolume is
    // KVO-observable, which is the iOS 8 precondition for seeing button presses.
    if (![session setCategory:AVAudioSessionCategoryAmbient error:&error]) {
        NSLog(@"[TraceLock] could not set the audio session category: %@", error);
    }
    if (![session setActive:YES error:&error]) {
        NSLog(@"[TraceLock] could not activate the audio session: %@", error);
        return NO;
    }

    self.originalVolume = session.outputVolume;
    self.lastVolume = self.originalVolume;
    self.suppressEvents = YES;

    [self attachVolumeView];
    [self beginObserving];
    [self beginObservingInterruptions];

    // Park the volume in the middle so both buttons can produce a change.
    if (self.volumeSlider != nil) {
        self.volumeSlider.value = kParkedVolume;
        self.lastVolume = self.volumeSlider.value;
    }

    self.active = YES;
    [self performSelector:@selector(liftSuppression)
               withObject:nil
               afterDelay:kWriteSuppressionWindow];
    return YES;
}

- (void)stop {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(liftSuppression)
                                               object:nil];

    if (self.active) {
        self.suppressEvents = YES;
        if (self.volumeSlider != nil) {
            self.volumeSlider.value = self.originalVolume;
        }
    }

    self.active = NO;
    [self endObserving];
    [self endObservingInterruptions];

    [self.volumeView removeFromSuperview];
    self.volumeView = nil;
    self.volumeSlider = nil;
    self.suppressEvents = NO;

    NSError *error = nil;
    if (![[AVAudioSession sharedInstance] setActive:NO
                                       withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                             error:&error]) {
        NSLog(@"[TraceLock] could not deactivate the audio session: %@", error);
    }
}

#pragma mark - Setup

- (void)attachVolumeView {
    // An MPVolumeView is the only sanctioned way to write the system volume. Its
    // presence also suppresses the volume HUD overlay, which would otherwise
    // flash on top of the paper on every press — hence the off-screen frame.
    self.volumeView = [[MPVolumeView alloc] initWithFrame:CGRectMake(-2048.0, -2048.0, 120.0, 40.0)];
    self.volumeView.showsVolumeSlider = YES;
    self.volumeView.showsRouteButton = NO;

    UIWindow *window = [UIApplication sharedApplication].keyWindow;
    if (window == nil) {
        window = [[[UIApplication sharedApplication] windows] firstObject];
    }
    if (window != nil) {
        [window addSubview:self.volumeView];
    } else {
        NSLog(@"[TraceLock] no window available for the MPVolumeView; volume cannot be parked");
    }

    self.volumeSlider = [self firstSliderInView:self.volumeView];
    if (self.volumeSlider == nil) {
        NSLog(@"[TraceLock] MPVolumeView exposed no slider; unlocking by volume button will only "
              @"work while the volume is not already at an end stop");
    }
}

- (UISlider *)firstSliderInView:(UIView *)view {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:[UISlider class]]) {
            return (UISlider *)subview;
        }
        UISlider *nested = [self firstSliderInView:subview];
        if (nested != nil) {
            return nested;
        }
    }
    return nil;
}

- (void)beginObserving {
    AVAudioSession *session = [AVAudioSession sharedInstance];
    if (!self.observingSession) {
        [session addObserver:self
                  forKeyPath:@"outputVolume"
                     options:NSKeyValueObservingOptionNew
                     context:TLVolumeObserverContext];
        self.observingSession = YES;
    }
    if (self.volumeSlider != nil && !self.observingSlider) {
        [self.volumeSlider addObserver:self
                            forKeyPath:@"value"
                               options:NSKeyValueObservingOptionNew
                               context:TLVolumeObserverContext];
        self.observingSlider = YES;
    }
}

- (void)endObserving {
    if (self.observingSlider && self.volumeSlider != nil) {
        [self.volumeSlider removeObserver:self forKeyPath:@"value" context:TLVolumeObserverContext];
    }
    self.observingSlider = NO;

    if (self.observingSession) {
        [[AVAudioSession sharedInstance] removeObserver:self
                                             forKeyPath:@"outputVolume"
                                                context:TLVolumeObserverContext];
    }
    self.observingSession = NO;
}

#pragma mark - Interruptions (sleep, calls, alarms)

- (void)beginObservingInterruptions {
    if (self.observingInterruptions) {
        return;
    }
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleSessionInterruption:)
                                                 name:AVAudioSessionInterruptionNotification
                                               object:nil];
    self.observingInterruptions = YES;
}

- (void)endObservingInterruptions {
    if (!self.observingInterruptions) {
        return;
    }
    [[NSNotificationCenter defaultCenter] removeObserver:self
                                                    name:AVAudioSessionInterruptionNotification
                                                  object:nil];
    self.observingInterruptions = NO;
}

- (void)handleSessionInterruption:(NSNotification *)notification {
    if (!self.active) {
        return;
    }
    NSNumber *type = notification.userInfo[AVAudioSessionInterruptionTypeKey];
    if ([type integerValue] != AVAudioSessionInterruptionTypeEnded) {
        // The buttons cannot be observed while the session is taken away; nothing
        // to do until iOS hands it back.
        return;
    }
    [self reactivateSession];
}

/// Rebuilds what an interruption tore down: an active session, an attached
/// MPVolumeView, working observations, and the parked volume. Without this the
/// volume buttons go dead after a phone call — or after the screen sleeps.
- (void)reactivateSession {
    NSError *error = nil;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryAmbient error:NULL];
    if (![session setActive:YES error:&error]) {
        NSLog(@"[TraceLock] could not reactivate the audio session after an "
              @"interruption: %@", error);
        return;
    }

    if (self.volumeView.superview == nil) {
        [self attachVolumeView];
    }
    if (self.volumeSlider == nil) {
        self.volumeSlider = [self firstSliderInView:self.volumeView];
    }

    // Re-observe from scratch: an interrupted MPVolumeView can be replaced by the
    // system, and observing a stale slider produces no events at all.
    [self endObserving];
    [self beginObserving];

    self.suppressEvents = YES;
    if (self.volumeSlider != nil) {
        self.volumeSlider.value = kParkedVolume;
        self.lastVolume = self.volumeSlider.value;
    } else {
        self.lastVolume = session.outputVolume;
    }
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(liftSuppression)
                                               object:nil];
    [self performSelector:@selector(liftSuppression)
               withObject:nil
               afterDelay:kWriteSuppressionWindow];
}

#pragma mark - Notifications

- (void)liftSuppression {
    self.suppressEvents = NO;
    self.lastVolume = [AVAudioSession sharedInstance].outputVolume;
}

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
    if (context != TLVolumeObserverContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }

    if (self.suppressEvents || !self.active) {
        return;
    }

    float volume = [self volumeForObservedObject:object];
    if (fabsf(volume - self.lastVolume) < 0.0005f) {
        return; // Same value reported twice by the two observation points.
    }

    self.lastVolume = volume;

    CFTimeInterval now = CACurrentMediaTime();
    if (now - self.lastEventTime < kEventDebounce) {
        return;
    }
    self.lastEventTime = now;

    [self.delegate volumeWatcherDidDetectVolumeChange:self];
}

- (float)volumeForObservedObject:(id)object {
    if ([object isKindOfClass:[UISlider class]]) {
        return [(UISlider *)object value];
    }
    return [AVAudioSession sharedInstance].outputVolume;
}

@end
