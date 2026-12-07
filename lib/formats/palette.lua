-- palette: reading and writing colour palette files, so palettes can be
-- shared between images and with other programs (Aseprite, GIMP, lospec).
--
-- Reads (detected from the contents):
--   JASC-PAL (.pal)  "JASC-PAL", "0100", count, then "R G B" lines
--   GIMP (.gpl)      "GIMP Palette", then "R G B [name]" lines
--   hex (.hex/.txt)  one RRGGBB (or #RRGGBB) per line
-- Writes the format matching the file's extension (.gpl, .hex, else JASC).
-- Colours are 0xRRGGBB numbers; a palette is a list of 1..16 of them (more
-- are cut off). An image palette has slots 0..15 (see adimg.DEFAULT_PALETTE).
local adimg = require("lib.formats.adimg")

local M = {}
local floor = math.floor

local function rgb3(r, g, b)
  r, g, b = tonumber(r), tonumber(g), tonumber(b)
  if not (r and g and b) or r > 255 or g > 255 or b > 255 then return nil end
  return floor(r) * 65536 + floor(g) * 256 + floor(b)
end

-- Parses a palette file's contents. Returns colours (list), or nil, error.
-- A second result `cut` is true when the file had more than 16 colours.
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
        if not c then return nil, "bad colour: " .. line end
        cols[#cols + 1] = c
      end
    end
  else
    for line in text:gmatch("[^\n]+") do
      local hex = line:match("^%s*#?(%x%x%x%x%x%x)%f[^%x]")
      if hex then cols[#cols + 1] = tonumber(hex, 16)
      elseif line:match("%S") and not line:match("^%s*[;#%-]") then
        return nil, "not a palette file (JASC .pal, GIMP .gpl or hex)"
      end
    end
  end
  if #cols == 0 then return nil, "no colours in palette file" end
  local cut = #cols > 16
  while #cols > 16 do table.remove(cols) end
  return cols, cut
end

-- File contents for colours `cols` in `format` ("pal", "gpl" or "hex").
function M.serialize(cols, format)
  local out = {}
  if format == "hex" then
    for _, c in ipairs(cols) do out[#out + 1] = ("%06x"):format(c) end
  else
    if format == "gpl" then
      out[1] = "GIMP Palette"
      out[2] = "Name: adpaint"
      out[3] = "#"
    else
      out[1], out[2], out[3] = "JASC-PAL", "0100", tostring(#cols)
    end
    for _, c in ipairs(cols) do
      local r, g, b = adimg.rgb(c)
      out[#out + 1] = format == "gpl" and ("%3d %3d %3d\t#%06x"):format(r, g, b, c) or ("%d %d %d"):format(r, g, b)
    end
  end
  out[#out + 1] = ""
  return table.concat(out, "\n")
end

-- The format to write for a file name: "gpl", "hex" or "pal".
function M.formatFor(path)
  local ext = (path:match("%.([^%./]+)$") or ""):lower()
  if ext == "gpl" then return "gpl" end
  if ext == "hex" or ext == "txt" then return "hex" end
  return "pal"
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
  f.write(M.serialize(cols, M.formatFor(path)))
  f.close()
  return true
end

-- The 16 colours of an image palette (slots 0..15; nil = default) as a list.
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
