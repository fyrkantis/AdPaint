-- displays: finding, numbering and drawing on monitors (and the terminal),
-- for programs that show .adi images: picking text scales, drawing an image
-- centred with bars in its edge color, centred text, "No image".
--
--   local displays = require("lib.displays")
--   local list, err = displays.find({ names = { { name = "top", number = 2 } },
--                                      adjacent = true, network = true })
--   displays.number(list, { 1, 2, 3 })
--   for _, d in ipairs(list) do displays.measure(d); displays.drawImage(d, img, "bars") end
--
-- A display is { name, out (term-like object), isMonitor, number,
-- sizes (monitors: { {scale, w, h}, ... } after measure) }; the terminal is
-- the display named "terminal" ("term" is accepted when finding).
local adimg = require("lib.formats.adimg")

local M = {}
local floor, max, min = math.floor, math.max, math.min

-- Text scales a monitor supports.
M.SCALES = { 0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5 }

function M.isMonitor(name)
  if peripheral.hasType then return peripheral.hasType(name, "monitor") == true end
  return peripheral.getType(name) == "monitor"
end

-- "monitor_2" before "monitor_10".
function M.naturalLess(a, b)
  local function pad(s) return (s:gsub("%d+", function(n) return ("%012d"):format(tonumber(n)) end)) end
  return pad(a) < pad(b)
end

-- Monitors on the sides of this computer, in redstone.getSides() order.
function M.adjacentNames()
  local out = {}
  for _, side in ipairs(redstone.getSides()) do
    if M.isMonitor(side) then out[#out + 1] = side end
  end
  return out
end

-- Monitors reached through modems (not on a side), naturally sorted.
function M.networkNames()
  local sides, out = {}, {}
  for _, side in ipairs(redstone.getSides()) do sides[side] = true end
  for _, name in ipairs(peripheral.getNames()) do
    if not sides[name] and M.isMonitor(name) then out[#out + 1] = name end
  end
  table.sort(out, M.naturalLess)
  return out
end

-- Builds the display list, in this order: opts.names ({ name, number? }
-- entries; "term" is the terminal), then adjacent monitors (opts.adjacent),
-- then network monitors (opts.network). Duplicates are left out. With
-- nothing found and no names asked for, the terminal is used (unless
-- opts.noTerminal). Returns list, byName or nil, error.
function M.find(opts)
  local list, byName = {}, {}
  local function add(name, number)
    local isTerm = name == "term" or name == "terminal"
    if isTerm then name = "terminal" end
    local d = byName[name]
    if d then
      if number then d.number = number end
      return true
    end
    if isTerm then d = { name = name, out = term.current(), isMonitor = false }
    elseif M.isMonitor(name) then d = { name = name, out = peripheral.wrap(name), isMonitor = true }
    else return false end
    d.number = number
    list[#list + 1] = d
    byName[name] = d
    return true
  end
  for _, s in ipairs(opts.names or {}) do
    if not add(s.name, s.number) then return nil, "No monitor called " .. s.name end
  end
  if opts.adjacent then for _, n in ipairs(M.adjacentNames()) do add(n) end end
  if opts.network then for _, n in ipairs(M.networkNames()) do add(n) end end
  if #list == 0 then
    if (opts.adjacent or opts.network) and #(opts.names or {}) == 0 or opts.noTerminal then
      return nil, "No monitors found."
    end
    add("term")
  end
  return list, byName
end

-- Numbers the displays: numbers already set are kept, then `list` (if
-- given) numbers the rest in order, and any still without one get the next
-- number after the highest so far (so by default 1, 2, 3, ...).
function M.number(list, numbers)
  if numbers then
    for i, d in ipairs(list) do
      if numbers[i] and not d.number then d.number = numbers[i] end
    end
  end
  local highest = 0
  for _, d in ipairs(list) do
    if not d.number then d.number = highest + 1 end
    highest = max(highest, d.number)
  end
  return list
end

-- "1: left, 2: monitor_0, ..."
function M.describe(list)
  local parts = {}
  for _, d in ipairs(list) do parts[#parts + 1] = d.number .. ": " .. d.name end
  return table.concat(parts, ", ")
end

---------------------------------------------------------------------------
-- Text scales
---------------------------------------------------------------------------
-- Measures a monitor's size at every text scale (changing scale is slow, so
-- do it once, and again on monitor_resize). Safe on a detached monitor.
function M.measure(d)
  if not d.isMonitor then return end
  local sizes = {}
  pcall(function()
    for _, scale in ipairs(M.SCALES) do
      d.out.setTextScale(scale)
      local w, h = d.out.getSize()
      sizes[#sizes + 1] = { scale, w, h }
    end
  end)
  if #sizes == 0 then sizes[1] = { 0.5, 1, 1 } end
  d.sizes = sizes
end

---------------------------------------------------------------------------
-- Planning: monitors that aren't attached, and what part of an image shows
---------------------------------------------------------------------------
-- Size in characters of a monitor bw x bh blocks big at a text scale
-- (CC: Tweaked's formula: 2.5/16 block border on each side, characters
-- 6 x 9 / 64 block at scale 1).
function M.monitorSize(bw, bh, scale)
  local function round(x) return floor(x + 0.5) end
  return max(1, round((bw - 0.3125) * 64 / (6 * scale))), max(1, round((bh - 0.3125) * 64 / (9 * scale)))
end

-- A display for a monitor of bw x bh blocks that isn't attached, with its
-- sizes worked out instead of measured (for chooseScale and coverage).
function M.virtual(bw, bh)
  local sizes = {}
  for _, s in ipairs(M.SCALES) do
    local w, h = M.monitorSize(bw, bh, s)
    sizes[#sizes + 1] = { s, w, h }
  end
  return { name = bw .. "x" .. bh, isMonitor = true, sizes = sizes }
end

-- Parses "2x1,3x2,..." (monitor sizes in blocks) into { {2, 1}, {3, 2}, ... },
-- or nil, error.
function M.parseBlockList(text)
  local list = {}
  for item in (text or ""):gmatch("[^,%s]+") do
    local bw, bh = item:match("^(%d+)[xX](%d+)$")
    bw, bh = tonumber(bw), tonumber(bh)
    -- (servers can allow monitors bigger than the default 8x6 maximum)
    if not bw or bw < 1 or bh < 1 or bw > 64 or bh > 64 then
      return nil, "not a monitor size in blocks (like 3x2): " .. item
    end
    list[#list + 1] = { bw, bh }
  end
  if #list == 0 then return nil, "no monitor sizes given" end
  return list
end

-- Where an image `len` cells long starts on a screen `screen` cells long
-- when centred: the number of cells before it (negative = cropped).
-- drawImage uses this, so the rulers below always match what is shown.
function M.offset(len, screen) return floor((screen - len) / 2) end

-- The image cells (1-based, inclusive) visible in that case.
function M.visibleSpan(len, screen)
  local off = M.offset(len, screen)
  return max(1, 1 - off), min(len, screen - off)
end

-- For an image of w x h cells shown on every display of `list` (displays,
-- e.g. from M.virtual) with drawImage's scale choice for `mode`: how many
-- of the displays show each column (cols[1..w]) and row (rows[1..h]).
-- A column shown by all #list displays is always visible, by none never.
function M.coverage(w, h, list, mode)
  local cols, rows = {}, {}
  for x = 1, w do cols[x] = 0 end
  for y = 1, h do rows[y] = 0 end
  for _, d in ipairs(list) do
    local scale = M.chooseScale(d, w, h, mode or "compromise")
    local mw, mh
    for _, s in ipairs(d.sizes) do if s[1] == scale then mw, mh = s[2], s[3] end end
    local a, b = M.visibleSpan(w, mw)
    for x = a, b do cols[x] = cols[x] + 1 end
    a, b = M.visibleSpan(h, mh)
    for y = a, b do rows[y] = rows[y] + 1 end
  end
  return cols, rows
end

-- Whether a monitor_resize event for this display means the monitor itself
-- changed (blocks added or removed), so it must be measured again. Changing
-- the text scale fires monitor_resize too - also our own changes, from
-- measure() and every draw - and those must not trigger a re-measure and
-- redraw, or each redraw would cause the next. A size that matches what was
-- measured for the current scale is one of those.
function M.sizeChanged(d)
  if not d.isMonitor then return false end
  local ok, sc, w, h = pcall(function()
    local w, h = d.out.getSize()
    return d.out.getTextScale(), w, h
  end)
  if not ok then return false end -- detached: nothing to redraw
  for _, s in ipairs(d.sizes or {}) do
    if s[1] == sc then return s[2] ~= w or s[3] ~= h end
  end
  return true
end

-- Picks a text scale for an image of w x h cells. mode: "bars" (biggest
-- scale at which it all fits), "fill" (smallest that covers the monitor)
-- or "compromise" (least bars + cropping, cropping counting double).
function M.chooseScale(d, w, h, mode)
  local best, bestCost
  for k = #d.sizes, 1, -1 do -- largest scale first, so ties keep the bigger text
    local s = d.sizes[k]
    local mw, mh = s[2], s[3]
    local vis = min(w, mw) * min(h, mh)
    local crop, bars = 1 - vis / (w * h), 1 - vis / (mw * mh)
    local ok, cost
    if mode == "bars" then ok, cost = crop == 0, -s[1]
    elseif mode == "fill" then ok, cost = bars == 0, s[1]
    else ok, cost = true, 2 * crop + bars end
    if ok and (not bestCost or cost < bestCost - 1e-9) then best, bestCost = s, cost end
  end
  if not best then -- nothing qualifies: get as close as possible
    best = mode == "bars" and d.sizes[1] or d.sizes[#d.sizes]
  end
  return best[1]
end

-- The largest measured scale at which a w x h block of text fits with
-- `room` times its width and a free row above and below (else 0.5).
function M.textScale(d, w, h, room)
  for k = #d.sizes, 1, -1 do
    local s = d.sizes[k]
    if s[2] >= w * (room or 1) and s[3] >= h + 2 then return s[1] end
  end
  return 0.5
end

-- Sets the largest text scale up to `want` at which fits(w, h) is true
-- (trying scales downwards; 0.5 if none fits) and returns it. Only scales
-- that differ from the current one are set.
function M.fitScale(mon, want, fits)
  local sc = max(0.5, min(5, floor(want * 2 + 0.5) / 2))
  while true do
    if mon.getTextScale() ~= sc then mon.setTextScale(sc) end
    if sc <= 0.5 or fits(mon.getSize()) then return sc end
    sc = sc - 0.5
  end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
-- The pixels touching each side of a cell (teletext bits; the bottom-right
-- pixel, 32, is always the background).
local SIDE_BITS = { left = { 1, 4, 16 }, right = { 2, 8, 32 }, top = { 1, 2 }, bottom = { 16, 32 } }

-- The color (hex digit) along one side of cell cx of a composed row, or nil
-- when two colors touch that side. Text characters count as their background.
local function sideColor(row, cx, side)
  local ch, fg, bg = row[1]:sub(cx, cx), row[2]:sub(cx, cx), row[3]:sub(cx, cx)
  local b = ch:byte() - 128
  if b < 0 or b > 31 then return bg end
  local col
  for _, bit in ipairs(SIDE_BITS[side]) do
    local c = (bit < 32 and floor(b / bit) % 2 == 1) and fg or bg
    if col and c ~= col then return nil end
    col = c
  end
  return col
end

-- Colors for the bars around an image placed at (x0, y0) on a mw x mh
-- screen: every bar character continues the color of the image's edge
-- character next to it. Returns a function(x, y) -> hex digit for screen
-- positions outside the image, or nil when an edge character that a bar
-- touches has two colors on that side: such an edge is a pattern finer
-- than a character, which bars (one color per character) can't continue.
local function edgeFrame(rows, w, h, x0, y0, mw, mh)
  local x1, y1 = x0 + w - 1, y0 + h - 1 -- image's last screen column / row
  local left, right, top, bottom = {}, {}, {}, {}
  for cy = 1, h do
    local y = y0 + cy - 1
    if y >= 1 and y <= mh then
      if x0 > 1 then left[cy] = sideColor(rows[cy], 1, "left") or false end
      if x1 < mw then right[cy] = sideColor(rows[cy], w, "right") or false end
      if left[cy] == false or right[cy] == false then return nil end
    end
  end
  for cx = 1, w do
    local x = x0 + cx - 1
    if x >= 1 and x <= mw then
      if y0 > 1 then top[cx] = sideColor(rows[1], cx, "top") or false end
      if y1 < mh then bottom[cx] = sideColor(rows[h], cx, "bottom") or false end
      if top[cx] == false or bottom[cx] == false then return nil end
    end
  end
  return function(x, y)
    local cx = min(w, max(1, x - x0 + 1))
    local cy = min(h, max(1, y - y0 + 1))
    if y < y0 then return top[cx] end      -- (corners continue the corner cell)
    if y > y1 then return bottom[cx] end
    if x < x0 then return left[cy] end
    return right[cy]
  end
end

-- Shows an image (loaded, or with .px only, e.g. from convert) centred on the
-- display, choosing the text scale by `mode` on monitors, and cropped when
-- bigger. Bars around a smaller image continue its edge colors when the
-- edge is one color per character side (see edgeFrame), else they are the
-- palette's darkest color. The palette and the
-- picture switch at once.
function M.drawImage(d, img, mode)
  local out = d.out
  if not img.rows then adimg.rowsFromPixels(img) end -- e.g. fresh from convert
  if d.isMonitor then
    if not d.sizes then M.measure(d) end
    out.setTextScale(M.chooseScale(d, img.w, img.h, mode or "compromise"))
  end
  local mw, mh = out.getSize()
  local win = window.create(out, 1, 1, mw, mh, false)
  adimg.applyPalette(win, img.palette)
  win.setBackgroundColor(2 ^ adimg.darkest(img.palette))
  win.clear()
  local x0 = M.offset(img.w, mw) + 1
  local y0 = M.offset(img.h, mh) + 1
  local skip = x0 < 1 and 1 - x0 or 0 -- columns cropped on the left
  local rows = img.composed or adimg.compose(img)
  img.composed = rows
  local frame = (x0 > 1 or y0 > 1 or x0 + img.w <= mw or y0 + img.h <= mh)
    and edgeFrame(rows, img.w, img.h, x0, y0, mw, mh)
  if frame then
    for y = 1, mh do
      local bg = {}
      for x = 1, mw do
        local inside = x >= x0 and x < x0 + img.w and y >= y0 and y < y0 + img.h
        bg[x] = inside and "f" or frame(x, y) -- (inside is drawn over below)
      end
      win.setCursorPos(1, y)
      win.blit(string.rep(" ", mw), string.rep("0", mw), table.concat(bg))
    end
  end
  for cy = 1, img.h do
    local y = y0 + cy - 1
    if y >= 1 and y <= mh then
      local r = rows[cy]
      local a, b = skip + 1, skip + mw
      win.setCursorPos(max(1, x0), y)
      win.blit(r[1]:sub(a, b), r[2]:sub(a, b), r[3]:sub(a, b))
    end
  end
  win.setVisible(true)
end

-- Centred lines of text on black (default palette): the first line in
-- color `fg`, the rest light gray. Monitors get the largest scale at which
-- the longest line takes at most 1/room of the width (room defaults to 2,
-- i.e. about half). Lines wider than the screen are wrapped, never cut.
function M.drawText(d, lines, fg, room)
  local out = d.out
  local w = 0
  for _, l in ipairs(lines) do w = max(w, #l) end
  if d.isMonitor then
    if not d.sizes then M.measure(d) end
    out.setTextScale(M.textScale(d, w, #lines, room or 2))
  end
  adimg.applyPalette(out)
  out.setBackgroundColor(colors.black)
  out.clear()
  local mw, mh = out.getSize()
  local rows = {} -- { text, color }
  for i, l in ipairs(lines) do
    local c = i == 1 and (fg or colors.white) or colors.lightGray
    repeat
      rows[#rows + 1] = { l:sub(1, mw), c }
      l = l:sub(mw + 1)
    until l == ""
  end
  local y0 = max(1, floor((mh - #rows) / 2) + 1)
  for i, r in ipairs(rows) do
    out.setTextColor(r[2])
    out.setCursorPos(floor((mw - #r[1]) / 2) + 1, y0 + i - 1)
    out.write(r[1])
  end
end

-- Default palette, black, cursor home.
function M.clear(d)
  adimg.applyPalette(d.out)
  d.out.setBackgroundColor(colors.black)
  d.out.setTextColor(colors.white)
  d.out.clear()
  d.out.setCursorPos(1, 1)
end

-- Runs fn(d) without letting one display (e.g. one that was unplugged)
-- stop the others. Returns whether it worked.
function M.try(fn, d, ...)
  return (pcall(fn, d, ...))
end

return M
