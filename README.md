# Apophysis MS
Fractal flame editor, based on Apophysis 7X

If you are interested in Fractals, please visit https://www.michelesummo.it

Fork of: https://github.com/xyrus02/apophysis-7x and https://github.com/xyrus02/apophysis-plugins

Version 2.10. Adds images inside the fractal, pre-linked transforms, xaos between groups, more plugins, noise reduction with automatic settings, compressed RAW renders, filters between fractal and background, color reactions, WebP images, a new look that follows the scale of the screen, seven languages, a limit for the CPU, a command line and builds for Windows and Linux.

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

## An image inside the fractal: `pre_dc_image`

It is in the *Variations* tab of the editor, right under `linear` and outside the groups: more than a formula, it is a way to put an image in a
transform. Write its value, then in the *Variables* tab *Image...* chooses a PNG, JPEG, WebP, SVG, GIF, BMP or TIFF. Random flames and mutations never add it, and the
*Random* button does not change it.

The longest side of the image goes from -1 to 1, multiplied by the value of the variation, and the triangle moves, turns, stretches and bends it with the other
variations. **Where the image is completely transparent no point is calculated**; where it is partly transparent there are fewer. The colours are
those of the image, not of the gradient: in the copies made by the other transforms they fade into the gradient, as much as *Color speed* says.
*Direct color* mixes them with the gradient in the transform itself.

| Parameter | Values | What it does |
|---|---|---|
| `pre_dc_image_file` | an image | click to choose it, Del to remove it |
| `pre_dc_image_save` | 0 inside the flame (default), 1 relative path, 2 absolute path | where the image is kept when the flame is saved |
| `pre_dc_image_mode` | 0 insert (default), 1 paint | *insert*: the points are those of the image; *paint*: the points of the flame stay where they are and take the colour the image has there, and where it is transparent, or outside it, they are left out |
| `pre_dc_image_colors` | 0 of the image (default), 1 of the gradient | with 1 the brightness of the image is a position in the gradient |
| `pre_dc_image_x`, `_y`, `_angle` | numbers, degrees | move and turn the image in the triangle: to place it when it paints |
| `pre_dc_image_resolution` | 16 to 8192 (2048) | only for SVG: the longest side in pixels |

*Paint* on the final transform is like a stencil over the whole fractal.

**Where the image is kept.** *Inside the flame* writes its bytes in base64, in an element `<image>` of the flame: one file is enough, and the image is there only once
even if more transforms use it. *Relative path* copies it in the folder `images` next to the flame, unless it is already in the folder of the flame or in one below:
move them together. *Absolute path* writes where the image is, without copying it; if it is no longer there, or has changed, the one in use is saved in `images`. What is copied to the
clipboard has the image inside, unless the path is absolute, and a RAW render always does. If an image is missing the program says it, in the command line too, and the rest of the flame
works; the path stays written in the flame.

An image can have up to 64 million pixels and 64 MB. Photographs are turned as the camera was held. An SVG cannot bring in other files, and a path to the network or to the web
is not followed. Flames without images are calculated as before; those with an image do not use the faster calculation of the fine textures.

WebP needs the same library as the final images. SVG is drawn by [lunasvg](https://github.com/sammycage/lunasvg), in `apophysis-svg.dll` on Windows and `libapophysis-svg.so` on Linux, which must be next to the program;
`linux/svg.sh` builds both from its source. The text in an SVG uses the fonts of the computer that renders it, and is left out if the font is not there: to have it the same everywhere, turn it into paths.

## Size of the windows

The windows follow the scale of the screen (100 %, 125 %, 150 %...) and, on Windows, the size of the text chosen in the accessibility
settings: characters, controls and icons grow together and are drawn at that size, not enlarged afterwards. `Core/FormLayout.pas` does it for
every form; the sizes in the `.lfm` files are those at 100 %. With two screens of different scale, Windows adapts the picture of the
windows on the second one. The test groups `Misure100` ... `Misure200` check every window at each size: nothing cut, covered or outside.
Where a tall window does not fit in the screen, its settings get a scroll bar. The test groups `Comandi...` use every menu item, button, box and
slider of the windows, and list those that do nothing.

The pictures of the splash screen and of *About* are drawn once for each scale: `Resources/splash/genera.py` makes `splash.res`.

## Icons

The drawings are the SVG files in `Resources/icons`. After a change run `linux/icons.sh` (Inkscape is needed), which
makes `Resources/icons.res` again, with the sizes from 16 to 64: each scale of the screen has its own drawing. `Core/Icons.pas` says which menu and button has which icon.

## Languages

English, German, Spanish, French, Italian, Portuguese and Russian are built into the program. It starts in the language of the
system, or in English if that is not one of them; another one can be chosen in *Options > General*, from the next start. The
command line is always in English.

The texts are in `Languages/<code>.txt`, one `key=text` for each line, and the English ones in
`Core/Translation.pas`. After a change run `linux/languages.sh`, which makes `Resources/languages.res` again. What is
missing from a language appears in English. The `.xml` files of Apophysis 7X still work, in a folder `Languages` beside the program.

## Fractal and background

The *Background reaction* tab of *Adjust*, or *Background...* in the retouch, makes the two act on each other. Everything is off until it is asked
for. With a transparent background there would be nothing to react with: the settings wait, and work again as soon as the background is opaque.
The *Transparent* tick is in the same tab. *Automatic* chooses all the values from the light and the colours of the picture.

| `--backdrop` | Range (default) | What it does |
|---|---|---|
| `blend` | (`normal`) | what the background does to the colours of the fractal, see below |
| `blend-strength` | 0-100 % (100) | how far the colours can go |
| `opacity` | 0-300 % (100) | how much the fractal covers the background: under 100 it fades into it, over 100 its thin parts become fuller |
| `speed` | 5-10000 % (100) | the denser the fractal, the more it reacts; very high, even the thinnest parts react completely, at once |
| `angle` | -360-360 (120) | how far the gradient or the hue turns |
| `position`, `color` | 0-1000 (800), `RRGGBB` | the point of the gradient, or the colour, where the colours arrive |
| `light`, `light-size` | 0-200 % (0), 1-200 (25) | the fractal lights up the background around it, with its colours, and how far |
| `shadow` | 0-100 % (0) | the fractal casts a shadow on the background |
| `shadow-size`, `shadow-distance` | 1-200 (10), 0-100 (8) | how soft it is, and how far the background is |
| `shadow-angle` | 0-359 (45) | direction: 0 right, 90 down, 180 left, 270 up |
| `reflection` | 0-100 % (0) | the thinnest parts of the fractal take the colour of the background, with the same light |

The ranges are those of the sliders: a typed number can go beyond them. The reactions:

| `blend` | |
|---|---|
| `contrast` | darker and more colourful on a bright background, brighter on a dark one: it is always seen |
| `gradient`, `gradient-to` | the denser the fractal, the further its colours move along the gradient, or the nearer they come to `position` |
| `color`, `hue`, `opposite` | towards `color`; the hue turns by `angle`; the hue opposite to that of the background |
| `exclude` | where the fractal is dense the background is seen |
| `saturate`, `gray` | stronger colours, or none |
| `overlay`, `multiply`, `screen`, `add`, `difference` | the two pictures put together as in a paint program |

**Groups.** Each group of transforms (*Group* in the tab, *Colors* in the editor) can have its own reaction, opacity, speed, angle, position, colour, light,
shadow and reflection. The other groups follow the settings of the whole fractal. In the text the letter of the group comes first and its values follow with `:`.

The lengths are in thousandths of the picture, so a preview looks like the final render. The flame saves them, as `backdrop="light=60/B:opacity=50:blend=gradient:angle=90"`.

    ApophysisMS flame.flame -o image.png --backdrop auto
    ApophysisMS flame.flame -o image.png --backdrop light=80/light-size=40/blend=screen/blend-strength=50
    ApophysisMS flame.flame -o image.png --backdrop blend=contrast/speed=300/B:opacity=50:blend=hue:angle=90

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

## Colors of a whole group

In the *Colors* tab of the editor, *Change: the whole group* gives color speed, opacity and direct color to all the transforms of the group of the
selected one. An empty box means that they have different values. The color becomes a piece of the gradient, from - to: the transforms are spread in it
at the same distances as before, and the same number twice gives them all one color. Each change is undone with one step.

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
| `statistical` | knows how much noise each place has, because it is that of the number of its points, and joins only the parts that differ because of it | most flames: the most precise, try it first |
| `adaptive` | spreads the points over a disc where they are few, before the logarithm of the brightness | a fast result; very small dots |
| `nlm` | non-local means: averages the parts of the picture that look alike | fine, regular textures |
| `adaptive+nlm` | both, one after the other | the smoothest result |
| `bilateral` | averages near pixels with similar colours | soft surfaces with sharp edges |
| `median` | takes the middle value of the near pixels | strong grain without thin lines |

Each algorithm has its own parameters, kept when another one is chosen; *Defaults* in the window resets only the one in use.

| Parameter | Used by | Range (default) | What it does |
|---|---|---|---|
| `--noise-points` | adaptive, statistical | 2-200 (16), 0-200 (16) | points gathered in each disc: more of them, smoother picture. The statistical one spreads only what looks like nothing else |
| `--noise-spread` | adaptive | 1-20 pixels (8) | widest disc: lower it if thin lines fade |
| `--noise-minimum` | adaptive | 0-30 tenths of a pixel (0) | narrowest disc: it softens the dense parts too |
| `--noise-uniform` | adaptive | 0-100 (60) | evenness of the background: where the points are very few, wider discs instead of blotches; 0 is as in version 1.8 |
| `--noise-strength` | statistical, nlm, bilateral | 1-100 (50; 25 in `adaptive+nlm`) | how different the pixels averaged together can be; for the statistical one 50 is what the noise explains |
| `--noise-radius` | statistical, nlm, bilateral, median | 1-8 (5), 1-12 (8), 1-20 (8), 1-5 (2) pixels | how far they are searched |
| `--noise-patch` | statistical, nlm | 1-3 pixels (3), 1-3 (1) | area compared: 1 for grain, 3 for regular textures |
| `--noise-scales` | statistical | 1-3 (3) | how many times it looks at the picture, each one from twice as far: 1 removes only the fine grain |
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

**Tuning.** *Start tuning*, in the noise window and in the retouch, tries the algorithms and their parameters on the flame and writes the best ones in the panel on the right:
what is in that panel is all that acts on the picture, and can then be changed. It calculates some more points in a few areas, the noisiest ones and those with most small details, and keeps them aside: up to 20 seconds of them, when the flame is slow. Then it looks at which settings bring the render nearest
to these points, which the reduction has never seen: noise that was left and details that were erased count in the same way; while it searches, the lists and the sliders of the panel follow its trials, and the message says which settings are the best until then.
It can take a minute or more; *Stop* ends it at any time and keeps the best ones found. Moving a slider does the same, and starts from them. The row above the picture only says what to look for, and changes nothing by itself:

- *Where the noise is*: the whole picture, the parts with few points, the dense ones, or a zone drawn with the mouse on the picture;
- *Noise to remove*: *as much as it is good*, which stops where the details would be lost, or a percentage from 1 to 99. It is measured: 100 % would be two renders of the same flame
  without any difference between them. More of it also blurs the fine details. At the end the window says how much noise the chosen settings remove, also when what was asked cannot be reached;
- *Algorithm*: the most suitable, or the one on the right, of which only the values are found.

A picture that has almost no noise is left as it is. A percentage never wins over the picture: where reaching it would spoil it, the tuning stops before, and the message says so. From the command line:

    ApophysisMS flame.flame -o image.png --noise auto --noise-where sparse
    ApophysisMS flame.flame -o image.png --noise auto --noise-remove 80                 # percentage of the noise
    ApophysisMS flame.flame -o image.png --noise nlm --noise-tune                       # only the values of this algorithm

**Layers.** One setting for the whole picture is a bargain: the dark, empty parts, the soft ones and those full of fine lines want different things. A layer is a reduction of its own
for one kind of place, above that of the whole picture; there can be up to 9 of them. The places are told apart by two numbers from 0 to 100, measured on the points of the render around each pixel:

- *density*: how many points there are; 50 is the middle of the picture;
- *shapes*: how much there is to see once the noise is taken away; 0 is a flat place, high values are lines and textures.

The tuning measures each setting that it tries on nine kinds of place, and creates a layer only for those that are really better with values of their own; those that want the same are one layer. In the window they are in the
tab *Layers*, a table with a column for each layer and a line for each value: all of them can be changed, added or removed. *Soft border* is how gradually a layer mixes with what is below it. They are kept in the RAW too.

    ApophysisMS flame.flame -o image.png --noise statistical --noise-layer density=0-30/strength=90/points=0 --noise-layer shapes=50-100/patch=1/radius=8

What is not written in a layer has its usual value; `method` can be `statistical`, `adaptive` or `none`, which leaves those places as they are.

**In a zone.** Once a zone has been drawn, *Apply to* in the panel says whether the correction is for the whole picture or only for the zone, and *Out of the zone* how much of it the rest
receives: 0 % leaves it as it is, 100 % treats it in the same way. The tuning looks at the rest on its own and never gives it more than 75 %, because it matters less.
If the zone in use is drawn again, the picture waits for *Apply*. With *parts with few points* and *parts with many points* the same is done by `--noise-balance`.

    ApophysisMS flame.flame -o image.png --noise adaptive --noise-where 0,0,50,100 --noise-rest 25    # left, top, right, bottom, in percent

In the command line there is also `--noise-amount`, for the correction as a whole: 100 % is what the values say, less is weaker everywhere, more (up to 500) raises the values themselves,
`auto` finds it by trial for the given values. Settings saved with another amount than 100 show it in the window too, until they are tuned or reset.

**Everything automatic.** The retouch has *Automatic tones*, which chooses brightness, gamma, contrast and vibrancy, and *All automatic*, which goes on with the noise.
The render window can do it alone at the end of each render (*Automatic*, under *At the end*): noise, tones and noise, or noise with the algorithm that is set. How much noise to remove is what was asked in the noise window. The flame is not changed.
From the command line it is `--tones auto`, or `--tones 4,4,1,1` to give them. The program writes the options that it has
chosen, to use them again. The filter radius is always up to the user.

In the render window, *Settings and preview...* calculates a small picture with the quality of the final one, so the grain is
the same, and shows it next to the original while the parameters change. With *Post-process after completion*, all these
options are also beside the finished picture, together with gamma, brightness, contrast, vibrancy and filter radius, each with a box and a slider
(the box takes numbers beyond the end of the slider, up to 100 for gamma and 10000 for brightness): they can be changed as many times as needed,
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

**Fine textures.** Textures with very fine details need very high qualities, 5000 and more, and no noise reduction can replace the points that are missing.
*Fine textures*, in the render window, calculates many points together with the vector instructions of the processor (SSE4.1 or AVX2): the picture is the same, with other random points as in
every render, and each point costs less. It is on from the start; `--fine-textures off` or the box calculate one point at a time, as before. Variations
without a fast version and plugins are calculated by their own formula in the middle of the others, so a flame made mostly of them gains little. 3D flames when the distances are kept (for the RAW, the retouch or
the noise reduction), and flames with reactions, gain only on the calculation of the points, not on putting them in the picture.

**Threads.** The options have one number for the final render and one for the previews; at the start both are *All*, one thread for each processor.
In the command line it is `--threads`.

**CPU limit.** *Greatest CPU use (%)*, in the general options, is the share of all the processors together that renders, previews and the work after them may use:
with 50 % on four processors the whole program uses two of them, whatever the number of threads. The threads calculate at full speed and rest in between, so the picture is the same
and only takes longer. It can be changed while a render is going on. In the command line it is `--cpu 50`; without it there is no limit, whatever the options say.
Saving the file and what the windows do by themselves are not limited. `Core/CpuLimit.pas` does it: a new loop that calculates for long must call `Breathe`.

**The processors from the command line.** The four options can be used together, and also with `--resume` and `--develop`:

| option | what it does |
|---|---|
| `--threads N` | how many threads calculate (default: one for each processor) |
| `--fine-textures off` | one point at a time instead of many together (default: `on`) |
| `--cpu N` | greatest use of all the processors together, 1 to 100 % |
| `--cores 0-2,4` | only on these processors, counted from 0; without `--threads` there is one thread for each of them |
| `--priority low` | `normal`, `low` or `idle`: the other programs come first, but if nobody else works all the processors are used |

    ApophysisMS flame.flame -o image.png -q 2000 --cpu 50 --priority low

## Plugins

Plugins go in the `Plugins` folder next to the program. A plugin file is loaded the first time a flame uses it, once;
those enabled for random flames in the options are loaded at start. Names and parameters are remembered in
`ApophysisMS.plugins`, in the settings folder, which is updated when the files change.

The sources of all the plugins, those with the prefix `ms_` included, are in
[ms-apophysis-plugins](https://github.com/michele-summo/ms-apophysis-plugins). The program is built without them; to build them too, put them in the
folder `ms-apophysis-plugins`:

    git clone https://github.com/michele-summo/ms-apophysis-plugins
    plugin_build/build.sh linux        # or win64, win32

The results are in `plugin_build/out`.

**The variations in groups.** The *Variations* tab of the editor, the *Variation* menu, the options and the trend of the mutations list the variations
in ten groups, the same as the [page with their formulas](https://mikelab.it/apophysis-math/en/): a click on the title of a group in the editor closes or opens it, and the number
next to it says how many of its variations the transform uses. In the options the box of a group turns on or off all of it. The variations inside the
program have their group in `Core/VariationGroups.pas`; a plugin says its own, and without it is listed under *Others*. With `plugin_build/include/apoplugin.h`:

    APO_PLUGIN("my_variation");
    APO_GROUP("polar");    /* linear, polar, complex, julia, waves, grids, shapes, blurs, depth or colour */
    APO_LEGACY;            /* only for the formula of an old version, kept for the flames of then */

Without that header, export `const char* PluginVarGetGroup(void)` and `int PluginVarIsLegacy(void)`.

In the editor `linear` and `pre_dc_image` are above all the groups, and each group has first the original variations (white), then the added ones (light blue), then the plugins (yellow) and
those of old versions (pink); the button beside the search changes between this and the alphabetical order, and the choice is kept.

**Flames of Apophysis 2.09.** `bent`, `blob`, `cosine`, `exponential`, `fan`, `heart`, `julia`, `perspective`, `popcorn`, `power`, `rings` and `waves`, which Apophysis 7X had taken
away, are there again with the formulas of 2.09 (`Variations/varClassic.pas`), and so is `sinq`, a plugin of those years. A flame with the `hole` of that time, which had only
`hole_radius`, is converted when it is opened.

**Random values.** In the *Variables* tab of the editor each variation has its name above its parameters, with a *Random* button which gives them values that suit
its formula. A plugin says which ones with an optional function; without it the button is off. With `plugin_build/include/apoplugin.h`, after the variables:

    APO_RANDOMIZE
    {
        VAR(my_power) = RND_INT(2, 6);                    /* a whole number */
        VAR(my_dist) = RND_OR(0.5, 1, RND(0.5, 2));       /* 1 half of the times, otherwise from 0.5 to 2 */
        VAR(my_angle) = RND_PM(0.1, 1);                   /* from 0.1 to 1, positive or negative */
        return TRUE;
    }

Without that header, export `int PluginVarRandomize(void* variation, double (*rnd)(void))`: `rnd` gives numbers from 0 to 1. The variations inside the program
have a method `Randomize` instead (`Core/BaseVariation.pas`).

## Building

Free Pascal 3.2.2 and Lazarus 4 are enough, on both systems. In Lazarus, open `ApophysisMS.lpi`; or:

| | |
|---|---|
| Windows | `windows\build.cmd` |
| Linux (Qt5) | `linux/build.sh` |
| Windows programs, from Linux | `linux/setup-win64.sh` once, then `TARGET=win64 linux/build.sh` |
| Plugins | `plugin_build/build.sh linux`, `win64` or `win32` (gcc, mingw-w64) |

`FineTextures` has some C code, already compiled in its folders `linux` and `win64`: a C compiler is needed only to change it, with `linux/fine.sh`.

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
`Scelte` and `Obiettivi` about the automatic settings (`Scelte` compares them with the best ones found by hand, `Obiettivi` asks for a given amount and stops them in the middle), `TrameFini` about the points calculated many at a time (every variation against its formula), `Sfondo` about the filters between fractal and background, `Immagini` about `pre_dc_image`, `Annulla` and the groups that begin like that about undo and redo (every box, drag, key and table; the `Comandi` groups do the same for every button and menu).
