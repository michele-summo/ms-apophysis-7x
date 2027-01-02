# Apophysis MS 2.10

An image can be part of the fractal, and undo and redo give back exactly the same flame. The
[README](https://github.com/michele-summo/ms-apophysis-7x/blob/v2.10/README.md) says how each thing works.

## Downloads

* `ms-apophysis-2.10.zip` is the program, for Windows and Linux at 64 bits.
* `ms-apophysis-2.10-plugins.zip` is the 175 plugins, for the same systems: the same as in 2.8.1.

Unpack both in the same place: the plugins go by themselves in the `Plugins` folder next to the program. Then start
`windows\ApophysisMS.exe`, or `linux/ApophysisMS` (Qt 5 is needed). The program also works without the plugins.

## New in 2.10

* **An image inside the fractal**: `pre_dc_image`, in the editor right under `linear`. It puts a PNG, JPEG, WebP, SVG, GIF, BMP or TIFF in a
  transform, with its own colours, or uses it to paint the points that are already there. Where the image is transparent no point is
  calculated.
* The image is kept inside the flame (base64), or with a path, relative to the flame or absolute: each transform can choose.
* Random flames and mutations never add it.
* SVG needs `apophysis-svg.dll` (Windows) or `libapophysis-svg.so` (Linux), which are in the package.
* Flames with an image do not work in older versions or in other programs: they ignore the image.
* **Undo and redo give back the same flame**. They lost decimals, and the contrast, the name of a transform and other values did not
  come back. Some changes took two steps or could not be undone (soloing a transform, resetting the curves). Entering a box and
  leaving it no longer changes the flame or clears what can be redone. A command that changes nothing leaves no step behind.
* A new flame asks for confirmation first, in the editor and in the main window.
* *Adjustment*: the values no longer lose decimals when the window shows them or when you write them, and the box of the camera height
  works. Changing the channel of a curve no longer changes its weights.
* A name with quotes or `<` in a transform no longer breaks the file of the flame.
* GIF images are read by the program itself: some good ones were refused or came out wrong, and damaged ones could write outside the
  memory.

Version 2.9, with only the images inside the fractal, was never released on its own.

# Apophysis MS 2.8.1

The plugins say where the program lists them, and those with the formula of an old version are in pink.

## New in 2.8.1

* 4 more plugins, with formulas that changed after the flames of 2009 and 2010: ex_209, fan2_209, handkerchief_209 and
  polygonal_209. To use them, change the name of the variation in the flame, as `PLUGINS.md` explains. The editor shows them in
  pink, after the other plugins of their group.
* Each plugin says its group, and whether it is of an old version: a new one no longer needs a change in the program.
* `sinusoidalyz` had x and y the wrong way round: now it gives what the original DLL gives.

# Apophysis MS 2.8

The first release since [2022-08-25](https://github.com/michele-summo/ms-apophysis-7x/releases/tag/2022-08-25), when the program was
still called MS Apophysis 7X: versions 1.0 to 2.7.1 were never released on their own, so what they brought is here too.

## New in 2.8

* 30 more plugins, for the flames of 2009 and 2010: boarders, checkers, cylindroid, expstretch, farblur, GlynnSim2, GlynnSim3,
  layered_spiral, lazyTravis, loq, ovoid, polygonal, pow_block, powscale, rosecurve, sigmoidxt, sinerot, sinusoidalxy,
  sinusoidalxz, sinusoidalyz, SPS, star, strangelinear2, SuperShape3d, swirl2, tri_boarders2, Truchet, waves2_wf, waves2b and
  wedge_julia.
* `epispiral` with thickness 0 and the old `bwraps7` give the same picture as in Apophysis 2.09.
* Flames with the old names `Transform1`, `Variation1`, `Variation2`, `variation3_1` and `sigmoid_shiftxt` still open.
* The sources of all the plugins are now in
  [ms-apophysis-plugins](https://github.com/michele-summo/ms-apophysis-plugins), and those of the program are no longer in the
  folder `apophysis7x` but one level above.

## New since 2022

**The program**

* Made with Free Pascal and Lazarus, for Windows and Linux. The Delphi project is gone, and with it the scripts and the export to
  UltraFractal.
* New look, with icons and windows that follow the scale of the screen, in seven languages.
* A command line, which renders without opening any window.
* A limit for the use of the CPU, and a number of threads for the renders and one for the previews.

**Color and transforms**

* Groups of transforms, which react where their points cross: 21 color reactions.
* Xaos between groups, and colors of a whole group.
* Filters between fractal and background: light, shadow, reflection, blend.
* The variations of Apophysis 2.09 that 7X had taken away, and the variations listed in groups.
* A *Random* button for the parameters of each variation, with values that make sense for its formula.

**Renders**

* Noise reduction with several methods, whose values are chosen by hand or found by the tuning, for the whole picture, a zone or up
  to nine layers.
* RAW files: a render can be retouched, or completed, without starting again.
* Fine textures: many points calculated together with SSE4.1 or AVX2. It took about a third of the time on the fine textures that were measured.
* Pictures bigger than the memory, made in parts.
* WebP images.

## Compatibility

* Flames of Apophysis 2.09 and 7X open.
* The program is for 64 bits only, so plugins for 32 bits do not work in it.
