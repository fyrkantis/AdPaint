-- palette: reading and writing color palette files, so palettes can be
-- shared between images and with other programs (Aseprite, GIMP, lospec).
--
-- Writes hex: the colors as RRGGBB, separated by spaces, on one line
-- (like the palette line of an .adi file).
-- Reads (detected from the contents):
--   hex              RRGGBB / #RRGGBB values separated by spaces or new
--                    lines (also AARRGGBB, as Paint.NET writes); lines
--                    starting with ; # or -- are comments
--   JASC-PAL (.pal)  "JASC-PAL", "0100", count, then "R G B" lines
--   GIMP (.gpl)      "GIMP Palette", then "R G B [name]" lines
-- Colors are 0xRRGGBB numbers; a palette is a list of 1..16 of them (more
-- are cut off). An image palette has slots 0..15 (see adimg.DEFAULT_PALETTE).
local adimg = require("lib.formats.adimg")

local M = {}
local floor = math.floor

local function rgb3(r, g, b)
  r, g, b = tonumber(r), tonumber(g), tonumber(b)
  if not (r and g and b) or r > 255 or g > 255 or b > 255 then return nil end
  return floor(r) * 65536 + floor(g) * 256 + floor(b)
end

-- Parses a palette file's contents. Returns colors (list), or nil, error.
-- A second result `cut` is true when the file had more than 16 colors.
function M.parse(text)
  text = text:gsub("\r", "")
  local cols = {}
  local first = text:match("^%s*([^\n]*)") or ""
  if first:match("^JASC%-PAL") or first:match("^GIMP Palette") then
    local jasc = first:match("^JASC%-PAL") ~= nil
    local n = 0
    for line in text:gmatch("[^\n]+") do
      n = n + 1
      -- JASC: line 2 is the version and line 3 the count, both single numbers
      local r, g, b = line:match("^%s*(%d+)%s+(%d+)%s+(%d+)")
      if r and not (jasc and n <= 3) then
        local c = rgb3(r, g, b)
        if not c then return nil, "bad color: " .. line end
        cols[#cols + 1] = c
      end
    end
  else
    for line in text:gmatch("[^\n]+") do
      if not line:match("^%s*;") and not line:match("^%s*%-%-") and not line:match("^%s*#%X") then
        for word in line:gmatch("[^%s,]+") do
          local hex = word:match("^#?(%x%x%x%x%x%x)$") or word:match("^#?%x%x(%x%x%x%x%x%x)$")
          if not hex then return nil, "not a palette file (hex, JASC .pal or GIMP .gpl)" end
          cols[#cols + 1] = tonumber(hex, 16)
        end
      end
    end
  end
  if #cols == 0 then return nil, "no colors in palette file" end
  local cut = #cols > 16
  while #cols > 16 do table.remove(cols) end
  return cols, cut
end

-- File contents for colors `cols`: RRGGBB values separated by spaces.
function M.serialize(cols)
  local out = {}
  for k, c in ipairs(cols) do out[k] = ("%06x"):format(c) end
  return table.concat(out, " ") .. "\n"
end

function M.load(path)
  local f = fs.open(path, "rb")
  if not f then return nil, "Cannot read " .. path end
  local text = f.readAll() or ""
  f.close()
  return M.parse(text)
end

function M.save(path, cols)
  local f, err = fs.open(path, "wb")
  if not f then return nil, err or ("Cannot write " .. path) end
  f.write(M.serialize(cols))
  f.close()
  return true
end

-- The 16 colors of an image palette (slots 0..15; nil = default) as a list.
function M.fromSlots(pal)
  pal = pal or adimg.DEFAULT_PALETTE
  local cols = {}
  for i = 0, 15 do cols[i + 1] = pal[i] end
  return cols
end

-- An image palette (slots 0..15) with `cols` in slots 0..#cols-1 and the
-- other slots taken from `base` (an image palette; default: the default).
function M.toSlots(cols, base)
  base = base or adimg.DEFAULT_PALETTE
  local pal = {}
  for i = 0, 15 do pal[i] = cols[i + 1] or base[i] end
  return pal
end

-- Whether an image palette is the default one (so it needn't be stored).
function M.isDefault(pal)
  for i = 0, 15 do if pal[i] ~= adimg.DEFAULT_PALETTE[i] then return false end end
  return true
end

return M
