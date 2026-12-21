#import "WebPImage.h"

#if HAVE_LIBWEBP
#include <webp/decode.h>
#endif

/// A decoded photo is checked against this before any pixels are allocated: a
/// hostile or corrupt header could otherwise ask for a huge buffer. 40 MP is far
/// past any camera this app runs on and still leaves room in a 32-bit address
/// space for the four bytes per pixel.
static const long long kMaxDecodedPixels = 40LL * 1000LL * 1000LL;

@implementation WebPImage

+ (BOOL)isAvailable {
#if HAVE_LIBWEBP
    return YES;
#else
    return NO;
#endif
}

+ (BOOL)isWebPData:(NSData *)data {
    if (data.length < 12) {
        return NO;
    }
    const unsigned char *bytes = (const unsigned char *)data.bytes;
    // "RIFF" <size> "WEBP" — the container every WebP file starts with.
    return memcmp(bytes, "RIFF", 4) == 0 && memcmp(bytes + 8, "WEBP", 4) == 0;
}

+ (UIImage *)imageWithWebPData:(NSData *)data {
#if HAVE_LIBWEBP
    if (![self isWebPData:data]) {
        return nil;
    }

    int width = 0;
    int height = 0;
    if (!WebPGetInfo((const uint8_t *)data.bytes, data.length, &width, &height)) {
        return nil;
    }
    if (width <= 0 || height <= 0 ||
        (long long)width * (long long)height > kMaxDecodedPixels) {
        return nil;
    }

    // One allocation for the whole photo; WebPDecodeRGBA returns malloc'd
    // memory, which the NSData below takes ownership of.
    uint8_t *pixels = WebPDecodeRGBA((const uint8_t *)data.bytes, data.length,
                                     &width, &height);
    if (pixels == NULL) {
        return nil;
    }

    // Core Graphics wants premultiplied alpha; libwebp hands back straight
    // alpha. Left unpremultiplied, translucent WebP edges render too bright.
    const size_t count = (size_t)width * (size_t)height;
    for (size_t i = 0; i < count; i++) {
        uint8_t *pixel = pixels + i * 4;
        const unsigned int alpha = pixel[3];
        if (alpha != 255) {
            pixel[0] = (uint8_t)((pixel[0] * alpha + 127) / 255);
            pixel[1] = (uint8_t)((pixel[1] * alpha + 127) / 255);
            pixel[2] = (uint8_t)((pixel[2] * alpha + 127) / 255);
        }
    }

    NSData *pixelData = [NSData dataWithBytesNoCopy:pixels
                                             length:count * 4
                                       freeWhenDone:YES];
    if (pixelData == nil) {
        free(pixels);
        return nil;
    }

    CGDataProviderRef provider =
        CGDataProviderCreateWithCFData((__bridge CFDataRef)pixelData);
    if (provider == NULL) {
        return nil;
    }

    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGImageRef imageRef = CGImageCreate((size_t)width, (size_t)height, 8, 32,
                                        (size_t)width * 4, colorSpace,
                                        kCGImageAlphaPremultipliedLast,
                                        provider, NULL, false,
                                        kCGRenderingIntentDefault);
    CGColorSpaceRelease(colorSpace);
    CGDataProviderRelease(provider);

    if (imageRef == NULL) {
        return nil;
    }

    UIImage *image = [UIImage imageWithCGImage:imageRef];
    CGImageRelease(imageRef);
    return image;
#else
    (void)data;
    return nil;
#endif
}

@end
