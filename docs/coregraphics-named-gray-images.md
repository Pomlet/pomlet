# Named grayscale images

GenericGrayGamma2_2 is a distinct immutable named monochrome color space. CGColorSpaceCopyName returns an owned copy; retained spaces and copied images preserve the name, one-component model and source bytes. The base color-space layout is unchanged.

G8 images retain the existing reader. GA88 images with last or premultiplied-last alpha use checked row/provider bounds. Straight alpha is multiplied once with nearest rounding; premultiplied bytes, including zero alpha, are preserved. Unsupported decode arrays and inconsistent named-gray formats are rejected. This does not add alphaNoneSkipLast support.

Eight-bit monochrome bitmap contexts derive 8-bit G or 16-bit GA storage and validate row/allocation bounds. Monochrome surfaces without an eight-bit span writer select the existing floating-point blend/rasterizer/writer path. RGB and CMYK format and dispatch behavior remain unchanged.

The unchanged public SDK NamedGrayImage fixture passes on native macOS and the combined Darling candidate: 15 exact G8/GA88 samples drawn into named sRGB, retained/copy ownership, unknown-name rejection, and exact same-profile G8/GA16 bitmap identity. Native Copy and Normal image draws produced the same encoded pixels. An earlier analytic gamma-to-sRGB assertion failed on native macOS (source8 produced8, not2) and was rejected; no such transfer is implemented or claimed. Arbitrary ICC conversion and CGColor matching remain separate requirements.

The candidate also preserves the committed coverage-rounding object. Strict MaskSamplingPixels and CoveragePixels source-in, plus existing mask/clip controls, are regression gates. This feature is a grayscale image prerequisite; asset decoding and actual Word display remain separate gates.
