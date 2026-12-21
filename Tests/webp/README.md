# WebP fixtures

Two small WebP files, plus a test that decodes them through the vendored decoder in
`vendor/libwebp`. CI compiles the vendored sources for the runner and runs
`decode_test` against these before building the app, then checks that the built iOS
binary contains `WebPDecodeRGBA`.

| File | What it is | Size | Makes the test check |
|---|---|---|---|
| `fixture.webp` | the app icon, 120×120, lossy quality 82 | 618 B | an opaque lossy file decodes to fully opaque pixels |
| `fixture-alpha.webp` | a filled circle on transparent, 80×80, lossless | 344 B | alpha survives, so the premultiply path in `WebPImage.m` is exercised |

Both were generated from this repository's own artwork with ImageMagick, which means
no third-party or generated imagery is involved:

```sh
convert Resources/Icon-60@3x.png -resize 120x120 -quality 82 Tests/webp/fixture.webp
convert -size 80x80 xc:none -fill '#e8b24a' -draw "circle 40,40 40,12" \
        -define webp:lossless=true Tests/webp/fixture-alpha.webp
```

Regenerate them with those two commands if the icon changes; keep them small, since
they are committed. The test also takes any non-WebP file (`Resources/Icon.png` is
passed by CI) and requires that it be rejected, so "it decoded" cannot pass by
accident.
