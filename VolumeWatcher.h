#import <Foundation/Foundation.h>

@class VolumeWatcher;

@protocol VolumeWatcherDelegate <NSObject>
/// Called once per hardware volume press. The watcher debounces duplicates and
/// ignores the volume change it performs itself while starting up.
- (void)volumeWatcherDidDetectVolumeChange:(VolumeWatcher *)watcher;
@end

/**
 Watches the hardware volume buttons and can park the system volume in the
 middle, so that both "up" and "down" presses cause a change while locked.

 Two iOS 8 mechanics are involved:

 * `AVAudioSession.outputVolume` is only KVO-observable while the session is
   active, so the watcher activates an Ambient session (Ambient is mixable and
   does not stop whatever the device is already playing).
 * An `MPVolumeView` is the only sanctioned way to *write* the system volume.
   Adding one to the window — even at an off-screen frame — also stops iOS from
   drawing the volume HUD on each press, which would otherwise flash over the
   paper being traced.
 */
@interface VolumeWatcher : NSObject

@property (nonatomic, weak) id<VolumeWatcherDelegate> delegate;

/// Volume the device had before `start`, restored by `stop`.
@property (nonatomic, assign, readonly) float originalVolume;

@property (nonatomic, assign, readonly) BOOL active;

/// Activates the session, hooks the off-screen MPVolumeView and parks the
/// volume near 0.5. Returns NO if the audio session could not be activated.
- (BOOL)start;

/// Restores the original volume and tears everything down. Safe to call twice.
- (void)stop;

@end
