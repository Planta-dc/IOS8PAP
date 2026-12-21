/*
 * Proves the vendored WebP sources in vendor/libwebp are complete: they are built
 * for the runner, the fixtures are decoded with them, and the results are checked.
 *
 * CI runs this before the iOS build. It cannot prove the ARM binary works — that
 * needs a device — but it does prove the source subset links on its own, that the
 * fixtures are real WebP files, and that decoding them yields sensible pixels
 * rather than garbage.
 *
 * Build (see .github/workflows/build.yml):
 *   cc -Ivendor/libwebp/src Tests/webp/decode_test.c libwebp-host.a -o decode_test
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <webp/decode.h>

static int has_suffix(const char *s, const char *suffix) {
    const size_t n = strlen(s);
    const size_t m = strlen(suffix);
    return n >= m && strcmp(s + n - m, suffix) == 0;
}

int main(int argc, char **argv) {
    int failures = 0;
    int checked = 0;

    for (int i = 1; i < argc; i++) {
        const char *path = argv[i];
        FILE *file = fopen(path, "rb");
        unsigned char *bytes = NULL;
        long size = 0;
        int width = 0, height = 0;
        uint8_t *rgba = NULL;

        if (file == NULL) {
            printf("FAIL %-34s cannot be opened\n", path);
            failures++;
            continue;
        }
        fseek(file, 0, SEEK_END);
        size = ftell(file);
        rewind(file);
        bytes = (unsigned char *)malloc((size_t)size);
        if (bytes == NULL || fread(bytes, 1, (size_t)size, file) != (size_t)size) {
            printf("FAIL %-34s cannot be read\n", path);
            fclose(file);
            free(bytes);
            failures++;
            continue;
        }
        fclose(file);

        if (has_suffix(path, ".png") || has_suffix(path, ".jpg")) {
            // A non-WebP file must be rejected, otherwise "does this decode?" says
            // nothing about format detection.
            if (WebPGetInfo(bytes, (size_t)size, &width, &height)) {
                printf("FAIL %-34s accepted a non-WebP file\n", path);
                failures++;
            } else {
                printf("ok   %-34s correctly rejected\n", path);
                checked++;
            }
            free(bytes);
            continue;
        }

        if (!WebPGetInfo(bytes, (size_t)size, &width, &height)) {
            printf("FAIL %-34s header does not parse\n", path);
            free(bytes);
            failures++;
            continue;
        }
        if (width <= 0 || height <= 0) {
            printf("FAIL %-34s header reports %dx%d\n", path, width, height);
            free(bytes);
            failures++;
            continue;
        }

        rgba = WebPDecodeRGBA(bytes, (size_t)size, &width, &height);
        if (rgba == NULL) {
            printf("FAIL %-34s decodes to nothing\n", path);
            free(bytes);
            failures++;
            continue;
        }

        long opaque = 0, translucent = 0, transparent = 0;
        unsigned long checksum = 0;
        const long pixels = (long)width * (long)height;
        for (long p = 0; p < pixels; p++) {
            const uint8_t *px = rgba + p * 4;
            if (px[3] == 255) {
                opaque++;
            } else if (px[3] == 0) {
                transparent++;
            } else {
                translucent++;
            }
            checksum = (checksum * 31u + px[0] + px[1] * 3u + px[2] * 7u + px[3]) & 0xFFFFFFFFu;
        }

        printf("ok   %-34s %dx%d opaque=%ld translucent=%ld transparent=%ld checksum=%08lx\n",
               path, width, height, opaque, translucent, transparent, checksum);

        // The alpha fixture must actually carry alpha, otherwise the premultiply
        // path in WebPImage.m is never exercised by this test.
        if (strstr(path, "alpha") != NULL && translucent + transparent == 0) {
            printf("FAIL %-34s expected alpha, found none\n", path);
            failures++;
        }
        // An opaque fixture must not come back translucent.
        if (strstr(path, "alpha") == NULL && opaque != pixels) {
            printf("FAIL %-34s expected %ld opaque pixels, got %ld\n", path, pixels, opaque);
            failures++;
        }

        WebPFree(rgba);
        free(bytes);
        checked++;
    }

    if (checked == 0) {
        printf("FAIL nothing was checked\n");
        return 1;
    }
    printf("\n%d file(s) checked, %d failure(s)\n", checked, failures);
    return failures == 0 ? 0 : 1;
}
