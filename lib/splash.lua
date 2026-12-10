-- the opening: a phrase is said in a speech bubble, note by note; an
-- answer bubble opens and the notes fly across, mirrored (an inversion);
-- then every note of the exchange flies up to build the title, and the
-- line under it says what this is. Silent; any key skips it.

local Title = include("lib/title")

local S = {}

S.DUR = 3.3
local WORD = "répartie"
local SC = 2
local TY = 9                    -- the title's ascender line
local Q = { 0, 2, 4, 7, 9, 7, 4, 5 }  -- the phrase, in semitones
local QT = { 0, 1, 2, 3, 4, 5.5, 6, 7 } -- and when, in eighths
local SAY0, SAY = 0.3, 0.1      -- the phrase, note by note
local ANS0, ANS = 1.15, 0.05    -- the notes fly across
local FLY = 0.3
local BUILD0 = 1.95             -- the notes build the title
local BFLY = 0.36
local LINE0 = 2.45

local function ease(x) x = util.clamp(x, 0, 1); return 1 - (1 - x) ^ 3 end
local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end

local function hash(i, k)
  local h = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
  return h - math.floor(h)
end

-- the two bubbles: the question top left, the answer bottom right
local BQ = { x = 8, y = 4, w = 64, h = 26, tail = "left" }
local BA = { x = 56, y = 34, w = 64, h = 26, tail = "right" }

local function q_xy(i) return BQ.x + 6 + QT[i] * 7, BQ.y + BQ.h - 6 - Q[i] * 1.6 end
local function a_xy(i) return BA.x + 6 + QT[i] * 7, BA.y + 6 + Q[i] * 1.6 end

local function bubble(b, k, l)
  -- k: how much of it is drawn (0..1), it opens from the tail
  if k <= 0 then return end
  local w, h = b.w * ease(k), b.h * ease(k)
  local x = (b.tail == "left") and b.x or (b.x + b.w - w)
  local y = b.y + (b.h - h) / 2
  screen.level(lv(l))
  screen.rect(math.floor(x) + 0.5, math.floor(y) + 0.5, math.floor(w), math.floor(h))
  screen.stroke()
  if k > 0.6 then
    -- the tail: the border opened where it leaves the bubble
    local ty = math.floor(y + h / 2)
    local xe = (b.tail == "left") and math.floor(x) or math.floor(x + w)
    local dx = (b.tail == "left") and -6 or 6
    screen.level(0)
    screen.rect(xe, ty - 2, 1, 4)
    screen.fill()
    screen.level(lv(l))
    screen.move(xe + 0.5, ty - 2.5)
    screen.line(xe + dx + 0.5, ty + 4.5)
    screen.line(xe + 0.5, ty + 1.5)
    screen.stroke()
  end
end

local cells, x0, src
local function layout()
  if cells then return end
  cells = Title.cell_list(WORD, SC)
  x0 = math.floor(64 - Title.cells(WORD) * SC / 2)
  for n, c in ipairs(cells) do
    -- each cell of the title comes out of a note of the exchange
    local k = (n - 1) % (2 * #Q) + 1
    c.from_a = k > #Q
    c.k = c.from_a and (k - #Q) or k
    c.t0 = BUILD0 + hash(n, 1) * 0.22 + (c[1] / 88) * 0.12
  end
end

local function contour(xy, n, l)
  screen.level(lv(l))
  for i = 2, n do
    local ax, ay = xy(i - 1)
    local bx, by = xy(i)
    screen.move(ax + 4, ay + 1)
    screen.line(bx, by + 1)
  end
  screen.stroke()
end

function S.draw(t)
  layout()
  screen.clear()
  screen.line_width(1)
  local gone = util.clamp((t - BUILD0) / 0.25, 0, 1)     -- the bubbles fade as the title builds
  -- the question
  bubble(BQ, t / 0.25, 9 * (1 - gone))
  local said = 0
  for i = 1, #Q do if t >= SAY0 + (i - 1) * SAY then said = i end end
  if said > 0 and gone < 1 then
    contour(q_xy, said, 3 * (1 - gone))
    for i = 1, said do
      local a = t - (SAY0 + (i - 1) * SAY)
      local x, y = q_xy(i)
      screen.level(lv((8 + 7 * math.exp(-a / 0.12)) * (1 - gone)))
      screen.rect(math.floor(x), math.floor(y), 5, 2)
      screen.fill()
    end
  end
  -- the answer: the same notes, mirrored
  bubble(BA, (t - ANS0 + 0.25) / 0.25, 9 * (1 - gone))
  if t > ANS0 + 0.15 and gone < 1 then
    -- the axis it turns the phrase around
    local k = util.clamp((t - ANS0 - 0.15) / 0.3, 0, 1)
    local _, ay = a_xy(1)
    screen.level(lv(2 * (1 - gone)))
    for x = BA.x + 4, BA.x + 4 + math.floor((BA.w - 8) * k), 3 do screen.rect(x, math.floor(ay) - 1, 2, 1) end
    screen.fill()
  end
  local landed = 0
  for i = 1, #Q do
    local a = t - (ANS0 + (i - 1) * ANS)
    if a > 0 and gone < 1 then
      local sx, sy = q_xy(i)
      local tx, ty = a_xy(i)
      if a < FLY then
        local e = ease(a / FLY)
        local x = sx + (tx - sx) * e
        local y = sy + (ty - sy) * e - math.sin(e * math.pi) * 8
        screen.level(lv(11))
        screen.rect(math.floor(x + 0.5), math.floor(y + 0.5), 3, 2)
        screen.fill()
      else
        landed = i
      end
    end
  end
  if landed > 0 and gone < 1 then
    contour(a_xy, landed, 3 * (1 - gone))
    for i = 1, landed do
      local a = t - (ANS0 + (i - 1) * ANS) - FLY
      local x, y = a_xy(i)
      screen.level(lv((8 + 7 * math.exp(-a / 0.12)) * (1 - gone)))
      screen.rect(math.floor(x), math.floor(y), 5, 2)
      screen.fill()
    end
  end
  -- the title, built from the notes
  if t >= BUILD0 then
    for _, c in ipairs(cells) do
      local a = t - c.t0
      if a > 0 then
        local tx, ty = x0 + c[1], TY + c[2]
        if a < BFLY then
          local sx, sy
          if c.from_a then sx, sy = a_xy(c.k) else sx, sy = q_xy(c.k) end
          local e = ease(a / BFLY)
          local x = sx + 2 + (tx - sx - 2) * e
          local y = sy + (ty - sy) * e - math.sin(e * math.pi) * 6
          screen.level(lv(10))
          screen.rect(math.floor(x + 0.5), math.floor(y + 0.5), SC, SC)
          screen.fill()
        else
          -- in its place: the shadow first, then the cell, flashing as it lands
          local land = math.exp(-(a - BFLY) / 0.12)
          screen.level(2)
          screen.rect(tx + 1, ty + 1, SC, SC)
          screen.fill()
          screen.level(lv(11 + 4 * land))
          screen.rect(tx, ty, SC, SC)
          screen.fill()
        end
      end
    end
  end
  -- the line under it, and a reply going back and forth
  if t > LINE0 then
    local a = util.clamp((t - LINE0) / 0.35, 0, 1)
    screen.font_face(1)
    screen.font_size(8)
    screen.level(lv(7 * a))
    screen.move(64, 42)
    screen.text_center("trade fours with the norns")
    for side = 0, 1 do
      for i = 0, 2 do
        local ph = (t - LINE0) * 6 - i * 0.8 - side * 3
        local l = (math.sin(ph) > 0.3) and 9 or 2
        screen.level(lv(l * a))
        screen.rect(((side == 0) and 50 or 70) + i * 3, 52, 2, 2)
        screen.fill()
      end
    end
  end
  screen.update()
end

return S
