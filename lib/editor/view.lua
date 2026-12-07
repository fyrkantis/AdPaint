-- Editor canvas: zoom, panning, screen <-> image coordinates and drawing
-- the image (with its text layer) into the canvas area. The maths and the
-- drawing are in lib/render.lua; this keeps each document's view state
-- (d.vx, d.vy, d.zoom) and places the canvas on screen (rows 2..H-3; with
-- rulers on, row 2 and column 1 hold the rulers and the image moves aside).
local render = require("lib.render")
local displays = require("lib.displays")
local adimg = require("lib.formats.adimg")

local floor, max = math.floor, math.max

return function(ed)
  local col = ed.U.col

  function ed.zoomInfo(d) return ed.ZOOMS[(d or ed.doc()).zoom] end

  -- Screen position of the canvas's top-left image character.
  local function origin()
    if ed.rulers then return 2, 3 end
    return 1, 2
  end

  -- The render view of a document's canvas.
  local function view(d)
    local z = ed.zoomInfo(d)
    local x0, y0 = origin()
    return { vx = d.vx, vy = d.vy, zw = z.zw, zh = z.zh, w = ed.W - x0 + 1, h = ed.viewH() - y0 + 2 }
  end
  local function store(d, v) d.vx, d.vy = v.vx, v.vy end

  -- Screen position -> (pixel x, pixel y, cell x, cell y).
  function ed.screenToImage(sx, sy)
    local x0, y0 = origin()
    return render.toImage(view(ed.doc()), sx - x0, sy - y0)
  end

  -- Screen position of image cell (cx, cy) (its middle character when zoomed).
  function ed.cellToScreen(cx, cy)
    local x0, y0 = origin()
    local c, r = render.cellToView(view(ed.doc()), cx, cy)
    return c + x0, r + y0
  end

  function ed.clampView(d) store(d, render.clamp(view(d), d.img)) end

  -- Pans so the image is in the middle of the canvas area (a big one shows
  -- its middle). Used for every new tab.
  function ed.centreView(d)
    local v = view(d)
    local img = d.img
    if v.zw then
      d.vx = floor((img.pw - floor(v.w / v.zw)) / 2)
      d.vy = floor((img.ph - floor(v.h / v.zh)) / 2)
    else
      d.vx = floor((img.w - v.w) / 2) * 2
      d.vy = floor((img.h - v.h) / 2) * 3
    end
    ed.clampView(d)
  end

  -- Keeps the pixel under (cxs, cys) (default: the view centre) in place.
  function ed.setZoom(level, cxs, cys)
    local d = ed.doc()
    local x0, y0 = origin()
    cxs, cys = cxs or floor(ed.W / 2), cys or floor(ed.viewH() / 2) + 2
    local v = view(d)
    d.zoom = level
    local z = ed.zoomInfo(d)
    store(d, render.zoom(v, d.img, z.zw, z.zh, cxs - x0, cys - y0))
  end

  function ed.toggleZoom() ed.setZoom(ed.doc().zoom % #ed.ZOOMS + 1) end

  function ed.pan(dx, dy) -- in screen characters
    local d = ed.doc()
    store(d, render.pan(view(d), d.img, dx, dy))
  end

  -- A quarter screen per step (the Pan tool's arrow buttons).
  function ed.panStep(dx, dy)
    ed.pan(dx * max(2, floor(ed.W / 4)), dy * max(2, floor(ed.viewH() / 4)))
  end

  -- Scrolls so that image pixel (px, py) is in the middle (touch panning).
  function ed.centreOn(px, py)
    local d = ed.doc()
    store(d, render.centreOn(view(d), d.img, px, py))
  end

  ---------------------------------------------------------------------------
  -- Rulers: a strip above and left of the canvas, colored per image column
  -- / row: green = shown on every listed monitor size, yellow = on some,
  -- red = on none (as adview shows it, in its default compromise mode).
  ---------------------------------------------------------------------------
  -- The monitor sizes the rulers are for, as virtual displays.
  function ed.rulerDisplays()
    local text = settings.get("adpaint.ruler_displays") or ed.RULER_DISPLAYS
    local list = displays.parseBlockList(text) or displays.parseBlockList(ed.RULER_DISPLAYS)
    local out = {}
    for i, b in ipairs(list) do out[i] = displays.virtual(b[1], b[2]) end
    return out, text
  end

  local cache = {}
  local function coverage(img)
    local list, text = ed.rulerDisplays()
    local key = img.w .. "x" .. img.h .. ":" .. text
    if cache.key ~= key then
      cache.key, cache.n = key, #list
      cache.cols, cache.rows = displays.coverage(img.w, img.h, list, "compromise")
    end
    return cache
  end

  function ed.toggleRulers()
    ed.rulers = not ed.rulers
    for _, d in ipairs(ed.docs) do ed.clampView(d) end
    if ed.rulers then ed.setStatus("Rulers: green = never cropped by monitors (Help)", 6) end
  end

  local HEX = adimg.IDX_TO_HEX
  -- The strips fill the bottom / right third of their cell, so they sit
  -- against the image. The bottom-right sub-pixel is always background, so
  -- these are the inverted characters (top two thirds / left two columns
  -- as foreground) with the strip color as background.
  local TOP, LEFT = "\143", "\149"

  local function drawRulers(d, v)
    local img = d.img
    local cov = coverage(img)
    local function color(count)
      return HEX[count == cov.n and col.good or count == 0 and col.bad or col.warn]
    end
    local back = HEX[col.void]
    local t, b = {}, {}
    for c = 0, v.w - 1 do
      local _, _, cx = render.toImage(v, c, 0)
      local inside = cx >= 0 and cx < img.w
      t[c + 1] = inside and TOP or " "
      b[c + 1] = inside and color(cov.cols[cx + 1]) or back
    end
    ed.win.setCursorPos(1, 2)
    ed.win.blit(" " .. table.concat(t), back:rep(v.w + 1), back .. table.concat(b))
    for r = 0, v.h - 1 do
      local _, _, _, cy = render.toImage(v, 0, r)
      local inside = cy >= 0 and cy < img.h
      ed.win.setCursorPos(1, r + 3)
      ed.win.blit(inside and LEFT or " ", back, inside and color(cov.rows[cy + 1]) or back)
    end
  end

  function ed.drawCanvas()
    local d = ed.doc()
    local v = view(d)
    local x0, y0 = origin()
    render.draw(ed.win, x0, y0, d.img, v, {
      text = ed.showText,
      void = { col.bar, col.void },
      contrast = col.text,
      frameColor = ed.showText and function(box)
        return (ed.sel and ed.sel.box == box) and col.hi or col.dim
      end or nil,
    })
    if ed.rulers then drawRulers(d, v) end
  end
end
