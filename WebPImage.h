#import <UIKit/UIKit.h>

/**
 WebP, decoded in memory.

 iOS has no WebP decoder before iOS 14, and this app runs on 8.0. So it carries
 one: libwebp's decoder sources are vendored under `vendor/libwebp` and compiled
 straight into the binary. Nothing is linked at runtime and nothing is written to
 disk — a `.webp` is turned into pixels, wrapped in a `UIImage`, and handed to
 `TraceImageView`, whose normal path re-encodes it to `tracelock-photo.jpg`.

 Deliberately no temporary `.jpg` on the way through: decoding to pixels and
 letting the existing JPEG write happen once avoids a second lossy pass over the
 photo for no benefit.
 */
@interface WebPImage : NSObject

/// YES when the data starts with the RIFF/WEBP signature. Cheap, no decoding.
+ (BOOL)isWebPData:(NSData *)data;

/// Decodes WebP bytes to a `UIImage`, or nil if the data is not WebP, is
/// truncated, or is absurdly large. Opaque formats (VP8, VP8L, with or without
/// alpha) are all handled by libwebp.
+ (UIImage *)imageWithWebPData:(NSData *)data;

/// Whether this build actually contains the vendored decoder.
+ (BOOL)isAvailable;

@end
