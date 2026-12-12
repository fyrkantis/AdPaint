# adpaint: images for CC: Tweaked advertisement screens

```
adpaint.lua        image editor: command line (help/setup/convert), then lib/editor
adview.lua         shows .adi files on numbered monitors and/or the terminal (slideshows,
                   multi-image ads spread over several monitors)

lib/formats/       image file formats
  adimg.lua        .adi file format: load/save/compose/draw (all a player needs)
  decode.lua       one entry point for the decoders: detect, info, decode rows
  png.lua  inflate.lua  jpeg.lua  bmp.lua   PNG/JPEG/BMP decoders, pure Lua
lib/convert.lua    PNG/JPEG/BMP -> .adi (resample, palette, 2-color quantise, dither),
                   in two stages (prepare: decode+resize, render: palette+quantise), so a
                   preview can be re-rendered quickly; convertFile() = "adpaint convert"
lib/displays.lua   monitors: find (by name, adjacent, network), number, text scales,
                   draw an image centred with bars, centred text, "No image"
lib/render.lua     pan/zoom view of an image (native teletext or zoomed pixels) into
                   blit rows, plus screen <-> image coordinates
lib/paint.lua      drawing on images without any UI: brush, fill, line, 2-color cell
                   rule, canvas resize, scaling, text box geometry
lib/history.lua    undo/redo for any document holding an adimg image
lib/ui.lua         terminal UI toolkit: palette-proof colors, button rows, prompt,
                   multiple choice, anchor picker, scrolling message (mouse and touch)
lib/cli.lua        shell helpers: completion, "setup", yielding during long work
lib/features.lua   flags for optional parts, replaced by builds that leave them out

lib/editor/        the editor, split by concern; each module adds its functions to
                   one shared state table (see app.lua for the order):
  app.lua          display set-up and main loop
  state.lua        tabs/documents, tool settings, colors, undo glue
  view.lua         zoom, panning, coordinates, drawing the canvas
  text.lua         editing text boxes
  chrome.lua       tab bar, tool settings, palette row, tool bar, menu, draw()
  dialogs.lua      size/scale, color editor, special characters, help
  files.lua        open, import, save, close, quit, dropped files
  commands.lua     menu entries and keyboard shortcuts
  input.lua        mouse/touch/keys and event dispatch

build.py           bundles each program + the modules it uses into dist/ (release files)
tools/luamin.py    Lua minifier used by build.py --minify
```

## Writing your own programs
The modules in `lib/` don't depend on the editor, so other programs can use them (put the
program next to `lib/` and add it to `PROGRAMS` in build.py to get a bundle). For example, a
program that converts a dropped image and shows it on every monitor around the computer:
```lua
package.path = "/" .. fs.combine(fs.getDir(shell.getRunningProgram()), "?.lua") .. ";" .. package.path
local adimg = require("lib.formats.adimg")
local convert = require("lib.convert")
local displays = require("lib.displays")

local img = assert(convert.convertFile("photo.jpg", { w = 60 }))
adimg.save(img, "photo.adi")
local list = assert(displays.find({ adjacent = true }))
displays.number(list)
for _, d in ipairs(list) do displays.drawImage(d, img, "bars") end
```

## Install
Download `adpaint.lua` (and `adview.lua`) from the latest
[release](https://github.com/fyrkantis/adpaint/releases): each is a single file with the
libraries bundled in. Drag them onto the computer while it is running `import`.
Alternatively keep the source layout (`adpaint.lua` next to a `lib/` folder).

`adpaint-lite.lua` is adpaint without image import, about a third smaller (66 KB instead of
95 KB minified): it opens and saves `.adi` files only (dropped `.adi` files open too), and has
no "Import image..." menu entry and no `convert` command. Everything else is the same code as
the full version. Convert images with the full adpaint, then use them in the lite one.

To make the bundles yourself, run `python3 build.py`; they are written to `dist/`
(which is not committed). Modules are found automatically (every `"lib.…"` string that names
a file in `lib/`), so new modules need no build changes.

The builds are listed in `TARGETS` in build.py. A target can leave optional parts out:
`exclude` names modules that are not bundled (each gets a stub that fails with a clear message
if anything still loads it), and `features` sets the flags in `lib/features.lua` that the code
checks before using those parts. That's how `adpaint-lite.lua` is made from the same sources.

`python3 build.py --minify` also writes minified bundles to `dist/min/` (about half the size:
comments and whitespace removed, local variables renamed to short names; globals, table fields
and strings are untouched, so they behave exactly like the normal bundles). Use the normal
bundles when you want readable error messages.

## Command line
```
adpaint [file ...]                 open .adi files in tabs (PNG/JPEG/BMP are imported)
adpaint -m <side> [-s <scale>] ... paint on an advanced monitor (text scale 0.5 unless set)
adpaint convert <image> [out.adi] [-w <cells>] [--height <cells>] [-c <2-16>]
                [-p optimised|default|<palette file>] [-d <0-100>] [--mode bars|fill|stretch] [--force]
adpaint setup                      enable filename completion at every boot
adpaint help
```
`convert` turns an image into an .adi without opening the editor (by default it fits the
terminal, uses 16 colors, an optimised palette and no dithering (`-d 80` suits photos), uses
bars (`--mode bars`) when both sizes are given, and writes next to the input).
Tab completion for subcommands, options, files and monitor names is active after adpaint has
run once; `adpaint setup` adds one line to your startup so it's there after reboots too.

## Viewer (adview)
```
adview <file|folder> ... [-m <name>[=<n>],...] [-a] [-n] [--numbers 1,2,3,...] [--identify]
                         [--mode compromise|bars|fill] [-t <seconds>] [-o random|name]
adview setup | help
```
* **Displays** (found once, at start-up; default: the terminal): `-m <name>` adds a monitor
  (`term` = the terminal), repeat it or separate names with commas. `-a` / `--adjacent` adds every
  monitor touching the computer, `-n` / `--network` every monitor on wired modems (sorted by name,
  so `monitor_2` comes before `monitor_10`). A display that is unplugged later is skipped.
* **Numbers**: displays are numbered 1, 2, 3... in the order `-m`, adjacent, network. Give a
  number with `-m top=2`, or number all of them in that order with `--numbers 1,2,3,1,2,3`
  (numbers given with `-m` win). A display without one gets the next number after the highest
  so far. Displays may share a number. `--identify` shows each display's name (the one `-m`
  wants, e.g. `monitor_3` for a networked monitor) in large yellow text, with its number below,
  until a key is pressed; the terminal lists them all. Use it with `-a -n` to find out what
  your monitors are called.
* **Ads**: every file given, and in every folder given each `.adi` file and each **subfolder**
  (a multi-image ad). A subfolder's images are sorted by name: image 1 goes to display(s) 1,
  image 2 to display(s) 2, and so on, starting over when there are more displays than images.
  A single image ad shows on every display. Example for a platform with two rows of three
  monitors that can't be seen at the same time:
  `adview ads -a -n --numbers 1,2,3,1,2,3`.
* Ads change every `-t` seconds (default 10), in random order (default, no repeats back to
  back) or by name. Right after each delay the folders are looked at again, so ads can be added,
  changed or removed by other programs while adview runs; unreadable files are skipped. With
  nothing to show, every display says "No image". Ctrl+T stops (Q too, on the terminal).
* Text scale per monitor: **bars** uses the biggest scale at which the whole image fits (bars around
  it; see below), **fill** the smallest scale at which the image covers the
  monitor (cropped, centred), and **compromise** (default) whichever scale gives the least bars +
  cropping, with cropping counting double.
* **Bars** (where the image is smaller than the monitor) continue the image's edge: each bar
  character takes the color of the edge character next to it. Bars are one color per character,
  so a pattern finer than that can't be continued: when any edge character next to a bar has two
  colors touching that side, all bars are the palette's darkest color instead.
* A single image file just stays on the monitors after adview exits (on the terminal, a key
  closes it). Put the command in the computer's startup to run an ad board unattended.
* Tab completion for files, options, modes and monitors, like adpaint (`adview setup` makes it
  survive reboots). The old `adview <file> <monitor side>` form still works.

## Editor
* New canvases are 18x6 cells by default. That's the size monitors of 2x1, 3x2, 4x2, 5x3, 6x3,
  7x4, 8x4, 9x5 and 10x5 blocks all show at about their biggest text scale (scale = width in
  blocks / 2, at most 5) in adview's compromise mode: each shows it whole or one column / row
  short, with at most a few columns of bars. Monitors of 2:1 blocks are relatively wider than
  the others, so no size fits all of them exactly. 36x12 is the same fit with half-size text
  and twice the detail.
* **Rulers** (`R`, or "Rulers" in the menu) show how much of the image survives being cropped
  by monitors. adview shows an image at the text scale that suits each monitor best and centres
  it there; on a monitor whose shape differs from the image's, the edges that don't fit are cut
  off (or bars are added). The strips above and left of the canvas work this out for a list of
  monitor sizes and color every column and row: **green** = shown on all of those monitors,
  **yellow** = cropped away on some of them, **red** = cropped away on all of them. Keep text and
  anything important in the green area. The calculation is the same one adview uses (default
  compromise mode). "Ruler sizes..." changes the monitor sizes in blocks, or resets them to the
  default `2x1,3x2,4x2,5x3,6x3,7x4,8x4,9x5,10x5` (saved in the setting `adpaint.ruler_displays`).
* **Color palette...** in the menu: **Import** a palette file into the image (**Match** moves every pixel
  and text color to the nearest new color, so the picture looks the same; **Replace** puts the
  new colors into the slots, recoloring the picture), **Export** the image's 16 colors, or
  **Reset** to the default CC colors. Exported files hold the colors as hex, separated by spaces
  (`f0f0f0 f2b233 ...`, like the palette line of an .adi file). Importing also reads hex files
  with one color per line (lospec.com, Paint.NET's AARRGGBB too) and **.adi images**: picking an
  .adi file uses that image's palette (the default CC colors if it has none), handy for giving
  several ads the same colors. Up to 16 colors are used.
* Layout, top to bottom: tabs, canvas, a **settings bar** for the current tool, the palette, and
  the tool bar. Tools show as icon + name, or just icons on narrow screens (pocket computers).
* Opened and new images start centred in the canvas area (a big one shows its middle).
* Tabs: the top row. `=` opens the menu, `×` closes a tab, `+` adds a blank canvas.
  The two arrows at the top right are undo and redo (also Ctrl+Z / Ctrl+Y).
  Opening a PNG/JPEG/BMP imports it. Dragging image files onto the window imports them too.
  Opening a file that is already open opens it again as an unsaved copy (`name-copy.adi`,
  `name-copy2.adi`, ...), so the original tab stays as it is.
* Left click paints with the **L** color and right click with **R**; pick both in the palette row.
  Each tab remembers its own L/R; a new tab starts with the darkest and brightest color
  (black / white with the default palette).
* Tools: **Brush** (Size and Dither 1..8, 8 = solid, in the settings bar. With dithering,
  brushes bigger than 2 are soft: dense in the middle, fading towards the rim),
  **Fill** (always solid), **Text**, **Pick**, **Pan** (settings bar arrows scroll the view).
* **Zoom** (`Z`) toggles between the real teletext view and a zoomed view where each cell is
  6x6 characters (3x2 per pixel, so pixels look square). At 1x the mouse can only aim at whole
  cells, so the brush paints whole cells there.
* **Resize...** in the menu, or the size at the bottom right: change the **canvas** size (crop/extend) or
  **scale the image** (text boxes move along). Resizing the canvas asks which corner, side or
  the centre to keep the image at (tap a square twice, or use the arrows and Enter). Scaling
  always gives exactly the size you enter; if that changes the aspect ratio you choose **Bars**
  (keep the ratio, bars in the R color), **Fill** (keep the ratio, crop the overflow) or
  **Stretch**, and for Bars/Fill an anchor (centre by default).
* Every prompt and question on the bottom row has touch buttons (OK/Cancel, Save/Discard/Cancel...),
  so nothing gets stuck on a touch-only monitor. File prompts suggest completions (grayed out):
  Tab, Right or tapping the field accepts, Up/Down cycles.
* Panning: middle-drag, the arrow keys (hold Shift for bigger steps), the scroll wheel
  (hold Shift to scroll sideways), or the Pan tool.
* Text tool: click to add a box or select one (clicking just after the end of a line continues
  that line), type to edit it (Enter adds a line), drag or use
  the settings bar's arrows to move it. While a box is selected, L/R in the palette set the text
  and background color, "No bg" makes the background transparent, and **Chars** opens a grid of
  special characters the keyboard can't type (the CC font's symbols); tap one to insert it. When zoomed in, text boxes get a thin frame (yellow when selected)
  so you can see how the letters line up with the image. `H` / `Txt` hides the text layer; the pixels under it are still there.
* Shortcuts: Ctrl+N/O/S/W/Q/Z/Y/E, Tab next tab, B F T I P tools, `[ ]` size, `, .` dither.
* **Q** closes or cancels popups: the character picker, the color editor (restoring the color),
  the anchor picker, the choice bars at the bottom (Resize, Color palette, ...) and Help.
  Text fields have no key for it (Q types a Q); use their Cancel button.
  Ctrl+E (or just E) edits the L color (also in the menu): separate R, G and B values with `<<` `<` `>` `>>`
  buttons (steps of 16 / 1), tap a value to type it, or `Hex...` for a hex code (Enter there
  applies it and closes the editor, Q closes the editor without changes). Keyboard:
  Up/Down pick a channel, Left/Right step (Shift: 16), digits type a value. Every change is
  previewed live; Cancel restores the color.
* **Touch monitors** (`-m`, taps only): the palette row gets a "Sets L / Sets R" toggle that
  decides which color a tap picks (also for Pick), the Pan tool scrolls the tapped spot to the
  middle, and text boxes move with the arrows. The text scale comes from `-s <scale>`, else the
  setting `adpaint.text_scale` (default 0.5); "Text scale..." in the menu changes it and saves it
  as that setting (or run `set adpaint.text_scale 1` in the shell). A scale so big that the
  tool settings (Size / Dither) would be cut off is lowered to the largest that fits, also when
  the monitor is made smaller.
* **Help** (in the menu) scrolls: More / Space move a third of a screen, Up/Down a line, the
  scroll wheel and Page Up/Down work too. It closes with Close, Enter, Q or Backspace.
* When a paint would give a cell a third color, the cell keeps the new color plus its most
  common other color, and any remaining pixels snap to whichever of those two is nearer.

## Import
Drag image files from your computer straight onto the adpaint window (no need for `import`),
use Import image in the menu, open them from the command line, or use `adpaint convert`.
Files dropped while a prompt is open are imported once it closes. CC: Tweaked limits how big a
dropped file can be (server config `upload_max_size`), so very large photos may need shrinking first.

First you choose the size in cells (a cell is 2x3 pixels; if it changes the aspect ratio you get
the same Bars / Fill / Stretch choice as when scaling). The image is then decoded once and shown
as a **preview** in a new tab, with an optimised palette, all 16 colors and no dithering, and
every later choice updates it right away:

1. **Palette**: **optimised** (stored in the file and applied to the monitor), the **default** CC
   palette, or a palette **file** / .adi image (the image uses exactly its colors, e.g. to give
   several ads the same colors).
2. **Colors** (2-16, not asked for a palette file): how many palette colors the image may use;
   the preview changes as you type.
3. **Dithering** strength (0-100, default 0 = none; about 80 suits photos); the preview changes
   as you type.

Cancelling any of these removes the preview tab. Only the first step reads the file, so the
preview updates are quick (the palette and dithering are worked out again, nothing more).

Bars get a palette slot of their own when the image uses fewer than 16 colors: the darkest of
the spare slots, so recoloring that slot later changes only the bars. With all 16 colors in use
they are the darkest color. In every choice bar the default (what Enter picks) is highlighted.

* Images with up to 4096 colors (logos, maps, pixel art) keep their **exact colors**. With more
  colors than allowed, they are picked by "pixel count x distance to the colors already
  chosen", so small but distinct colors (text, lines) survive. Without dithering, every shrunk
  pixel takes one real color of its area (favouring thin details over the background), so the
  result stays crisp; with dithering, pixels are averaged and the exact colors dithered. The
  strength is how much of each pixel's color error is passed on to its neighbours
  (Floyd-Steinberg error diffusion).
* Photos (more colors) get a fitted palette: a median cut that always splits the color group
  with the largest error (so a big flat background can't use up the palette), plus k-means.

With fewer colors, the spare palette slots stay free for drawing on top later (with an optimised
palette they are filled with default colors that differ most from the image's). Transparent
areas are composited over the R color.

* PNG: every color type, bit depths 1-16, Adam7 interlacing, tRNS transparency.
* JPEG: baseline and progressive, any chroma subsampling, grayscale/YCbCr/RGB/CMYK,
  restart markers, EXIF rotation. When the image is at least 8x bigger than the target, only
  the DC coefficients are decoded, which is much faster and uses far less memory.
* BMP: 1/4/8/16/24/32 bpp, uncompressed or bitfields. RLE is not supported.
* Not supported: WebP, GIF, arithmetic-coded or lossless JPEG.

## .adi format (version 1)
Plain ASCII lines, so files survive pastebin/wget:
```
ADIMG 1
size <w> <h>                      cells
palette <16 x RRGGBB>             optional, color index 0..15
text <x> <y> <fg> <bg> <n>        1-based cell position, hex colors, bg "-" = transparent
<n lines of text>
data
<pattern row>  w chars, base32 0-v: bits 1,2,4,8,16 = TL,TR,ML,MR,BL pixel uses fg
<fg row>       w hex chars          (the bottom-right pixel is always bg)
<bg row>       w hex chars
...            (3 lines per cell row)
```
To display a row: `term.blit(pattern:gsub(".", B32_TO_CHAR), fg, bg)`, which is what
`adimg.compose` / `adimg.draw` do. Precompose once, and each frame is just blits.
