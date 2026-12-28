# Apophysis MS
Fractal flame editor, based on Apophysis 7X

If you are interested in Fractals, please visit https://www.michelesummo.it

Fork of: https://github.com/xyrus02/apophysis-7x and https://github.com/xyrus02/apophysis-plugins

Version 2.1. Adds pre-linked transforms, xaos between groups, more plugins, noise reduction with automatic settings, compressed RAW renders, filters between fractal and background, color reactions, WebP images, a new look that follows the scale of the screen, seven languages, a command line and builds for Windows and Linux.

## Command line

With options, the program renders without opening any window (on Linux, no display is needed):

    ApophysisMS flame.flame -o image.png -w 1920 -q 200
    ApophysisMS flames.flame --all -o image.png       # image-001.png, image-002.png...
    ApophysisMS --info flames.flame                   # list the flames in a file
    ApophysisMS --help

On Windows a `.bat` file waits for the end of each render, but the command prompt gives the control back at once: to wait there,
write `start /wait ApophysisMS` and the options.
Exit code: 0 done, 1 error, 2 wrong command line.

## Images

A new flame is 960x540 (16:9), to work on it in a part of the screen; the render window proposes Full HD, 1920x1080, for its final
image. The size of a flame can be changed in *Adjust > Image size*, and that of the final image in the render window.

| Format | Compression | Transparency |
|---|---|---|
| PNG | without loss | yes |
| WebP | the percentage is chosen, or without loss | yes |
| JPEG | the percentage is chosen | no |
| BMP | none | in a second file |

*Transparent background*, in the render window, or `--transparent`, leaves the background out: without it the image has the colour of the
background that the flame has.

From the command line, the extension of the output chooses the format; `--image-quality N` (1-100) is for JPEG and WebP, `--lossless`
for WebP. The program writes WebP with [libwebp](https://developers.google.com/speed/webp): on Linux that of the system (package
`libwebp7`), on Windows `libwebp.dll`, which must be next to the program. `linux/webp-win64.sh` builds it from its source.

## Size of the windows

The windows follow the scale of the screen (100 %, 125 %, 150 %...) and, on Windows, the size of the text chosen in the accessibility
settings: characters, controls and icons grow together and are drawn at that size, not enlarged afterwards. `apophysis7x/Core/FormLayout.pas` does it for
every form; the sizes in the `.lfm` files are those at 100 %. With two screens of different scale, Windows adapts the picture of the
windows on the second one. The test groups `Misure100` ... `Misure200` check every window at each size: nothing cut, covered or outside.
Where a tall window does not fit in the screen, its settings get a scroll bar. The test groups `Comandi...` use every menu item, button, box and
slider of the windows, and list those that do nothing.

The pictures of the splash screen and of *About* are drawn once for each scale: `apophysis7x/Resources/splash/genera.py` makes `splash.res`.

## Icons

The drawings are the SVG files in `apophysis7x/Resources/icons`. After a change run `linux/icons.sh` (Inkscape is needed), which
makes `Resources/icons.res` again, with the sizes from 16 to 64: each scale of the screen has its own drawing. `apophysis7x/Core/Icons.pas` says which menu and button has which icon.

## Languages

English, German, Spanish, French, Italian, Portuguese and Russian are built into the program. It starts in the language of the
system, or in English if that is not one of them; another one can be chosen in *Options > General*, from the next start. The
command line is always in English.

The texts are in `apophysis7x/Languages/<code>.txt`, one `key=text` for each line, and the English ones in
`apophysis7x/Core/Translation.pas`. After a change run `linux/languages.sh`, which makes `Resources/languages.res` again. What is
missing from a language appears in English. The `.xml` files of Apophysis 7X still work, in a folder `Languages` beside the program.

## Fractal and background

*View > Fractal and background...*, or *Background...* in the retouch, makes the two act on each other. Everything is off until it is asked for, and
nothing happens if the picture is transparent: there would be no background. *Automatic* chooses all the values from the light and the colours
of the picture: light on dark backgrounds, a shadow on bright ones. Then each of them can be changed.

| `--backdrop` | Range (default) | What it does |
|---|---|---|
| `light` | 0-200 % (0) | the fractal lights up the background around it, with its colours |
| `light-size` | 1-200 (25) | how far the light arrives |
| `shadow` | 0-100 % (0) | the fractal casts a shadow on the background |
| `shadow-size`, `shadow-distance` | 1-200 (10), 0-100 (8) | how soft it is, and how far the background is |
| `shadow-angle` | 0-359 (45) | direction: 0 right, 90 down, 180 left, 270 up |
| `reflection` | 0-100 % (0) | the thinnest parts of the fractal take the colour of the background, with the same light |
| `blend`, `blend-strength` | (`normal`), 0-100 % (100) | how the colours are put together: `normal`, `add`, `screen`, `multiply`, `overlay`, `difference` |

The lengths are in thousandths of the picture, so a preview looks like the final render. The flame saves them, as `backdrop="light=60/light-size=30"`.

    ApophysisMS flame.flame -o image.png --backdrop auto
    ApophysisMS flame.flame -o image.png --backdrop light=80/light-size=40/blend=screen/blend-strength=50

## Color reactions

The points of a flame overlap, and Apophysis averages their colors. Here the overlap can do something else: each transform
belongs to a group, A to H (*Colors* tab of the editor), and each group reacts with those below it where they meet.
*Adjust > Adjust colors* (F5) has the groups and the reactions at hand; *View > Color reactions...* (F9, or the button in the toolbar) shows the groups, their order and what each one does, with a preview and an explanation.
Only the intersection changes. With all the transforms in one group, as in every existing flame, nothing does. With *Also with itself*
a group reacts where its own transforms cross too, even if it is the only one; in the files and in the command line it is `:inside`.

| Reaction | What happens in the intersection |
|---|---|
| `original` | average of the colors, as always |
| `gradient` | the gradient turns by `angle`; 360° is the whole gradient |
| `gradient-to` | the gradient moves forward to `position` (0-1000): colors that are past it go on to the end, start again and arrive there |
| `gradient-color` | the gradient turns by `angle` and becomes `color`, even one that it does not contain |
| `gradient-around` | the gradient turns in rings around a point of the picture (`x`, `y`, `radius`) |
| `add`, `screen` | lighten: like two lights, or more softly |
| `difference` | what the two colors do not have in common |
| `opposite` | hue opposite to that of the mixture |
| `saturate` | the mixture, as saturated as possible |
| `exclude` | a hole: the background is seen |
| `vivid`, `hue` | the hue between the two, without the gray of the average; the same, turned by `angle` |
| `gray` | no saturation |
| `top-hue`, `top-light`, `top-color` | hue, brightness, or hue and saturation of the group above |
| `cover` | the group above hides the others |
| `subtract`, `multiply` | the color above is taken away from the one below; like two inks |
| `intersect` | only the intersection is left |

The more points cross, the more they react. All the reactions have `strength` (0-100 %) and `speed` (5-10000 %, default 100): when it is
low the effect is full only where many points cross, with soft edges; at the highest it is full at once, as soon as the groups
touch. These are the ranges of the sliders: a number that is typed can be higher, up to 1000 % of strength and 1000000 % of speed. The order of the groups matters for `top-...`,
`cover` and `subtract`.

Groups and reactions are saved in the flame. The command line can replace them, from the lowest group to the highest:

    ApophysisMS flame.flame -o image.png --reactions A/B:screen:speed=300/C:gradient-color:color=FF8000

Each group after the first takes 32 bytes more for each point of the picture multiplied by the square of the oversample; with
the gradient reactions 8 more for each group.

## Xaos between groups

The *Xaos* tab of the editor has two columns, from each transform to the selected one and from the selected one to each. *Between groups* sets how often a transform of one group is followed by one of another. It multiplies the xaos
between the single transforms. The flame saves only what is not 1, as `group_chaos="A-B:0/B-A:2.5"` (from A to B never, from B to A two and a half
times as often); other programs ignore it.

## Noise reduction

A flame rendered with few points for each pixel is grainy. The render window and the command line can clean the picture
after the points have been calculated; it is off by default, and the editor preview never changes.
In the window *Settings and preview...* density, filter radius and oversample can be tried too: the preview is calculated again
and the values go back to the render window.

| `--noise` | What it does | Good for |
|---|---|---|
| `adaptive` | spreads the points over a disc where they are few, before the logarithm of the brightness | most flames |
| `nlm` | non-local means: averages the parts of the picture that look alike | fine, regular textures |
| `adaptive+nlm` | both, one after the other | the smoothest result |
| `bilateral` | averages near pixels with similar colours | soft surfaces with sharp edges |
| `median` | takes the middle value of the near pixels | strong grain without thin lines |

Each algorithm has its own parameters, kept when another one is chosen; *Defaults* in the window resets only the one in use.

| Parameter | Used by | Range (default) | What it does |
|---|---|---|---|
| `--noise-points` | adaptive | 2-200 (16) | points gathered in each disc: more of them, smoother picture |
| `--noise-spread` | adaptive | 1-20 pixels (8) | widest disc: lower it if thin lines fade |
| `--noise-minimum` | adaptive | 0-30 tenths of a pixel (0) | narrowest disc: it softens the dense parts too |
| `--noise-uniform` | adaptive | 0-100 (60) | evenness of the background: where the points are very few, wider discs instead of blotches; 0 is as in version 1.8 |
| `--noise-strength` | nlm, bilateral | 1-100 (50; 25 in `adaptive+nlm`) | how different the pixels averaged together can be |
| `--noise-radius` | nlm, bilateral, median | 1-12 (8), 1-20 (8), 1-5 (2) pixels | how far they are searched |
| `--noise-patch` | nlm | 1-3 pixels (1) | area compared: 1 for grain, 3 for regular textures |
| `--noise-falloff` | bilateral | 10-200 % of the radius (50) | weight of the far pixels |
| `--noise-threshold` | median | 0-100 (0) | smaller differences are left as they are |

These are the ranges of the sliders. A number typed in the box next to a slider, or in the command line, can be higher: up to 100000 points,
discs and radii of 50 pixels, strength 1000. `adaptive+nlm` has the parameters of both. For all of them: `--noise-detail` (percentage of the original left, default 0),
`--noise-balance` (-100 to 100, default 0: above 0 the correction fades where the points are many, below 0 where they are few) and
`--speckles` (0-100, removes isolated points, also without an algorithm). `--spots` (0-100) removes the small spots of another
colour, bright or dark, up to `--spot-size` pixels wide (1-6, default 3), and leaves lines and shapes.

`--noise-space 3d` is for flames with depth. In `2d`, the default, near points of the picture are treated alike; in `3d`
those at another distance from the camera count less, so what is in front does not mix with what is behind.
`--noise-tolerance` (1-100 % of the depth of the flame, default 10) says how far apart two parts must be. Where the flame is a
cloud, with points at every distance in the same place, and in flat flames, the result is close to that in 2D.

    ApophysisMS flame.flame -o image.png -w 1920 -q 200 --noise adaptive --noise-points 30 --noise-space 3d

**Automatic choice.** *Automatic*, in the noise window and in the retouch, tries the algorithms and their parameters on the flame and takes the best ones:
it calculates some more points in a few areas, and looks at which settings foresee them best. It usually takes less than half a minute, and can be stopped.
The values that it finds can then be changed; a picture that has almost no noise is left as it is. *Remove the noise from* says where: the whole picture, the parts with few points, the
dense ones, or an area drawn with the mouse on the picture; outside the area nothing changes. From the command line:

    ApophysisMS flame.flame -o image.png --noise auto --noise-where sparse
    ApophysisMS flame.flame -o image.png --noise adaptive --noise-where 0,0,50,100    # left, top, right, bottom, in percent

**Everything automatic.** The retouch has *Automatic tones*, which chooses brightness, gamma, contrast and vibrancy, and *All automatic*, which goes on with the noise.
The render window can do it alone at the end of each render (*Automatic*, under *At the end*): noise, or tones and noise. The flame is not changed.
From the command line it is `--tones auto`, or `--tones 4,4,1,1` to give them. The program writes the options that it has
chosen, to use them again. The filter radius is always up to the user.

In the render window, *Settings and preview...* calculates a small picture with the quality of the final one, so the grain is
the same, and shows it next to the original while the parameters change. With *Post-process after completion*, all these
options are also beside the finished picture, together with gamma, brightness and the others: they can be changed as many times as needed,
compared with the original and saved, without calculating the points again. If detail is missing, a higher quality is still
the only way to get it.

## Large and long renders

**Memory.** The counters take 32 bytes for each point of the picture multiplied by the square of the oversample, and the noise reduction and the
reactions need more. Before it starts, Apophysis looks at how much memory is free (on Linux also at the limits of services and
containers). If it is not enough, the picture is calculated in horizontal parts, one at a time. All the points are calculated again
for each part, so with 5 parts it takes about 5 times as long, but the result is the same and the program is not stopped by the system.
The render window says it before the start. *Memory limit*, or `--memory` with a number of MB, lets it use less than what is free.

With *Post-process after completion* all the counters are needed at the end: those that do not fit in the memory go to a temporary file in
`~/.cache/apophysis-ms` (in the temporary folder on Windows). 1 GB of the disk is always left free; without room for the file the picture is made
anyway, but it cannot be post-processed.

**Completing a render later.** *Finish later*, in the render window, stops the render and saves what was calculated in a file `.aporender`
beside the image; *Open a RAW...* goes on from there, even after a restart or on another computer. The file has the flame and all the settings;
it is compressed without any loss. It is removed when the image is written. From the command line:

    ApophysisMS flame.flame -o image.png -q 5000 --partial image.aporender --save-every 30
    ApophysisMS --resume image.aporender

With `--partial`, Ctrl+C and the requests to end of the system (SIGTERM) save it too. `--stop-after N` stops after N minutes, and the
program ends with code 3. On a server, this renders two hours every night until the image is ready:

    ApophysisMS --resume image.aporender --stop-after 120 --threads 3

**RAW.** *Save the RAW*, in the render window, or `--raw`, saves the counters of a render, with the flame and all the settings, in a file `.aporender`, compressed
without any loss. The file goes beside the image, or where you choose, in the box and with the button next to *Save the RAW*. *Open a RAW...* opens it in the retouch: tones, background and noise can be changed and saved without rendering again.
A render that was stopped gives a RAW too: when it is opened, it can be completed, or retouched as it is. From the command line:

    ApophysisMS flame.flame -o image.png -q 1000 --raw image.aporender
    ApophysisMS --develop image.aporender -o other.webp --noise auto --tones auto --transparent

**During the render** what is done at the end can still be changed: the name and the folder of the image and of the RAW, the format, noise reduction, automatic settings,
transparent background, retouch and shutdown.
What would change the points, such as size and quality, cannot.

**Threads.** The options have one number for the final render and one for the previews; at the start both are *All*, one thread for each processor.
In the command line it is `--threads`.

## Plugins

Plugins go in the `Plugins` folder next to the program. A plugin file is loaded the first time a flame uses it, once;
those enabled for random flames in the options are loaded at start. Names and parameters are remembered in
`ApophysisMS.plugins`, in the settings folder, which is updated when the files change.

## Building

Free Pascal 3.2.2 and Lazarus 4 are enough, on both systems. In Lazarus, open `apophysis7x/ApophysisMS.lpi`; or:

| | |
|---|---|
| Windows | `windows\build.cmd` |
| Linux (Qt5) | `linux/build.sh` |
| Windows programs, from Linux | `linux/setup-win64.sh` once, then `TARGET=win64 linux/build.sh` |
| Plugins | `plugin_build/build.sh linux`, `win64` or `win32` (gcc, mingw-w64) |

The Delphi project has been removed, and with it the scripts, which needed the commercial TMS Scripter.

## Threads

The threads that calculate never touch windows or bitmaps, which belong to the main thread: they write the pixels in their own memory
(`Rendering/ImageMaker.pas`) and the main thread makes the bitmap from them. A render is paused and stopped with flags that its threads
read between a batch of points and the next, never by suspending a thread from outside.
Who waits for the calculating threads uses `WaitOnly` (`Compat/WinCompat.pas`): in the main thread `TThread.WaitFor` also runs what is queued for the windows,
which could start the same preview again while it is being calculated.

Every render follows the same path (`TBaseRenderer.Render`): one or more slices, each a window on the rows of the whole grid of counters.
`Rendering/RenderStore.pas` has the counters on the disk, which are memory-mapped rows that look like ordinary arrays, and the format of the half-done renders.

## Tests

`linux/test.sh` runs the unit tests, `linux/test-cli.sh` tests the command line, and `plugin_build/tests/plugcheck.c`
compares the results of two builds of the plugins on Windows (or Wine). `linux/test.sh Memoria Rendering` runs only those groups, and
`APO_ONLY=HalfDoneInTheRenderWindow linux/test.sh Rendering` a single test. Among the groups, `Raw` is about the files of the counters, `Automatico` and
`Scelte` about the automatic settings (`Scelte` compares them with the best ones found by hand), `Sfondo` about the filters between fractal and background.
