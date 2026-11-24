# CALayer opacity ABI

The SDK declares `CALayer.opacity` as `float`. Cocotron declared its public
getter and setter as `CGFloat` (`double` on x86_64), so an SDK caller writing
0.5 left a tiny double value in the backing field. A direct SDK getter appeared
to return 0.5 while KVC boxed that value as zero. Renderer opacity then vanished.

The public property and accessors now use `float`. The private CGFloat backing
field remains unchanged, preserving existing ivar offsets. Recompile callers
against the corrected header, including AppKit NSView's `setOpacity:` call.

`tests/quartzcore/LayerOpacity.m` is compiled against the untouched macOS SDK.
It checks float runtime method encodings, the default value, direct and KVC
reads for 0, 0.5 and 1, and KVC writes. Native macOS and Darling passed; the
unchanged Darling provider failed the method encoding check with exit21.

Compile on Darwin with:

```sh
clang -Wno-deprecated-declarations tests/quartzcore/LayerOpacity.m -framework Foundation -framework QuartzCore -o /tmp/LayerOpacity
/tmp/LayerOpacity
```
