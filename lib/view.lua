-- the screen: a conversation. Two speech bubbles: yours above (its tail
-- toward you, on the left), the norns' below (its tail toward it, on the
-- right). Each phrase is drawn as notes on a line, the contour; the
-- answer's notes fly out of the question's, transformed (mirrored for an
-- inversion, shifted for a sequence...), and settle onto the harmony.
-- Beside the speaker's bubble, the bar of its turn and the beats.
--   page 1  the talk
--   page 2  the chart: the chords, whose bars they are, what was heard

local Title = include("lib/title")

local V = {}

local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end
local function ease(x) x = util.clamp(x, 0, 1); return 1 - (1 - x) ^ 3 end

local function text(x, y, s, l, align)
  screen.level(lv(l))
  screen.move(x, y)
  if align == "r" then screen.text_right(s)
  elseif align == "c" then screen.text_center(s)
  else screen.text(s) end
end

local function width(s) return (screen.text_extents(s)) end

-- ------------------------------------------------------------------------
-- the bubbles

V.QB = { x = 12, y = 8, w = 114, h = 24, side = "left", X0 = 16, X1 = 110, Yt = 13, Yb = 29 }
V.AB = { x = 0, y = 36, w = 114, h = 23, side = "right", X0 = 16, X1 = 110, Yt = 41, Yb = 55 }
local QB, AB = V.QB, V.AB

local function bubble_path(b)
  local x0, y0, x1, y1 = b.x + 0.5, b.y + 0.5, b.x + b.w + 0.5, b.y + b.h + 0.5
  local c = 2
  screen.move(x0 + c, y0)
  screen.line(x1 - c, y0)
  screen.line(x1, y0 + c)
  if b.side == "right" then
    local ty = y0 + 10
    screen.line(x1, ty)
    screen.line(x1 + 6, ty + 7)
    screen.line(x1, ty + 4)
  end
  screen.line(x1, y1 - c)
  screen.line(x1 - c, y1)
  screen.line(x0 + c, y1)
  screen.line(x0, y1 - c)
  if b.side == "left" then
    local ty = y0 + 13
    screen.line(x0, ty + 4)
    screen.line(x0 - 6, ty + 7)
    screen.line(x0, ty)
  end
  screen.line(x0, y0 + c)
  screen.close()
end

local function bubble(b, l)
  bubble_path(b)
  screen.level(0)
  screen.fill()
  bubble_path(b)
  screen.level(lv(l))
  screen.stroke()
end

local function legend(s, x, y, l, align)
  local w = width(s)
  local xl = (align == "c") and (x - w / 2) or ((align == "r") and (x - w) or x)
  screen.level(0)
  screen.rect(math.floor(xl) - 2, y - 6, w + 4, 6)
  screen.fill()
  text(x, y, s, l, align)
end

local function px(b, x, L) return b.X0 + util.clamp(x / L, -0.02, 1.04) * (b.X1 - b.X0) end
local function py(b, p, R)
  local f = (p - R.lo) / math.max(1, R.hi - R.lo)
  return math.floor(util.clamp(b.Yb - f * (b.Yb - b.Yt), b.Yt - 2, b.Yb + 2) + 0.5)
end

local function bar_lines(b, L)
  screen.level(1)
  for k = 1, math.floor(L / 4) - 1 do
    local x = math.floor(px(b, k * 4, L))
    for y = b.Yt - 1, b.Yb + 1, 2 do screen.rect(x, y, 1, 1) end
  end
  screen.fill()
end

local function playhead(b, pos, L)
  local x = math.floor(px(b, pos, L))
  screen.level(3)
  screen.move(x + 0.5, b.Yt - 2)
  screen.line(x + 0.5, b.Yb + 2)
  screen.stroke()
end

-- a phrase: its contour (a thin line from note to note) and its notes;
-- lev(n) gives each note's level (nil: not drawn)
local function phrase(b, notes, L, R, lev, line_l)
  if not notes or #notes == 0 then return end
  local prev
  screen.level(lv(line_l or 3))
  for _, n in ipairs(notes) do
    local l = lev(n)
    if l then
      local x, y = math.floor(px(b, n.x, L)), py(b, n.p, R)
      if prev then
        screen.move(prev[1] + 0.5, prev[2] + 0.5)
        screen.line(x + 0.5, y + 0.5)
      end
      local w = math.max(2, math.floor(n.d / L * (b.X1 - b.X0)) - 1)
      prev = { x + w - 1, y }
    end
  end
  screen.stroke()
  for _, n in ipairs(notes) do
    local l = lev(n)
    if l then
      local x, y = math.floor(px(b, n.x, L)), py(b, n.p, R)
      local w = math.max(2, math.floor(n.d / L * (b.X1 - b.X0)) - 1)
      screen.level(lv(l))
      screen.rect(x, y - 1, w, 2)
      screen.fill()
    end
  end
end

-- the speaker's count: the bar of its turn, big, and the four beats
local function count(side, t, now)
  local x, y, dy = 3, 9, 18
  local dx = { 0, 3, 6, 9 }
  if side == "right" then x, y, dy = 120, 36, 44; dx = { 117, 120, 123, 126 } else dx = { 0, 3, 6, 9 } end
  Title.draw(tostring(t.bar), x, y, 1, function() return 0, 0, 15 end)
  for i = 1, 4 do
    local l = 2
    if i < t.beat then l = 5 end
    if i == t.beat then l = 6 + 9 * math.exp(-(t.beat_f or 0) * 4) end
    screen.level(lv(l))
    screen.rect(dx[i], dy, 2, 2)
    screen.fill()
  end
end

local function typing(x, y, now, l)
  for i = 0, 2 do
    local h = math.max(0, math.sin(now * 7 - i * 0.9)) * 2
    screen.level(lv(l))
    screen.rect(x + i * 4, math.floor(y - h + 0.5), 2, 2)
    screen.fill()
  end
end

-- the device, drawn with the answer: an axis for an inversion, an arrow
-- for a displacement, a step at each new copy of a sequence, a tick at
-- each repeat of a fragment, quotation marks
local function device_marks(a, R, l)
  local fx = a.fx
  if not fx then return end
  local yb = AB.Yb + 2
  screen.level(lv(l))
  if fx.kind == "mirror" and fx.axis then
    local y = py(AB, fx.axis, R)
    for x = AB.X0, AB.X1, 3 do screen.rect(x, y, 2, 1) end
    screen.fill()
  elseif fx.kind == "slide" then
    local x0 = math.floor(px(AB, 0, a.L))
    local x1 = math.floor(px(AB, fx.dt, a.L))
    screen.move(x0 + 0.5, yb + 0.5)
    screen.line(x1 + 0.5, yb + 0.5)
    screen.stroke()
    screen.move(x1 - 1.5, yb - 1.5)
    screen.line(x1 + 0.5, yb + 0.5)
    screen.stroke()
  elseif (fx.kind == "shift" or fx.kind == "frag") and (fx.span or fx.period) then
    local step = fx.span or fx.period
    local n = fx.copies or fx.reps or 0
    for c = 1, n - 1 do
      local x = math.floor(px(AB, fx.start + c * step, a.L))
      if fx.kind == "shift" then
        local up = (fx.k or 0) > 0
        screen.rect(x, yb, 3, 1)
        screen.rect(x + 1, up and (yb - 1) or (yb + 1), 1, 1)
      else
        screen.rect(x, yb - 1, 1, 2)
      end
    end
    screen.fill()
  elseif fx.kind == "quote" and #a.notes > 0 then
    local n = a.notes[1]
    local x0 = math.floor(px(AB, n.x, a.L))
    local y0 = py(AB, n.p, R)
    screen.level(lv(l + 4))
    screen.rect(x0 - 5, y0 - 4, 1, 2)
    screen.rect(x0 - 3, y0 - 4, 1, 2)
    screen.fill()
  end
end

-- the answer: flying out of the question at the start of its turn, then
-- played note by note
local FLY, STAGGER = 0.42, 0.035
local function answer(d, now)
  local a, R = d.a, d.range
  if not a or not a.notes then return end
  local L = a.L
  local q = d.q
  local age = a.age
  if a.active and age and age < 1.4 then
    -- the flight
    for i, n in ipairs(a.notes) do
      local delay = math.min(0.5, (i - 1) * STAGGER)
      local e = (age - delay) / FLY
      local tx, ty = px(AB, n.gx or n.x, L), py(AB, n.gp or n.p, R)
      if n.sx then
        local sx, sy = px(QB, n.sx, q and q.L or L), py(QB, n.sp, R)
        if e > 0 and e < 1 then
          local k = ease(e)
          local x = sx + (tx - sx) * k
          local y = sy + (ty - sy) * k - math.sin(k * math.pi) * 6
          screen.level(lv(6 + 6 * k))
          screen.rect(math.floor(x + 0.5), math.floor(y + 0.5), 2, 2)
          screen.fill()
        end
      end
    end
  end
  device_marks(a, R, a.dim and 1 or 2)
  local function lev(n)
    local i = n.i
    if a.dim then return 4 end
    if a.active and age then
      local delay = math.min(0.5, (i - 1) * STAGGER)
      local e = (age - delay) / FLY
      if n.sx and e < 1 then return nil end
      if not n.sx and age < 0.45 then return nil end
    end
    if n.age then return 9 + 6 * math.exp(-n.age / 0.15) end
    if a.active then return 4 end
    return 8
  end
  for i, n in ipairs(a.notes) do n.i = i end
  -- each note settles from where the device put it onto the harmony
  local shown = {}
  for i, n in ipairs(a.notes) do
    local m = { x = n.x, d = n.d, p = n.p, age = n.age, sx = n.sx, i = i }
    if a.active and age and n.gp and n.sx then
      local delay = math.min(0.5, (i - 1) * STAGGER)
      local s = (age - delay - FLY) / 0.18
      if s < 1 then m.p = n.gp + (n.p - n.gp) * util.clamp(s, 0, 1) end
    end
    shown[#shown + 1] = m
  end
  phrase(AB, shown, L, R, lev, a.dim and 2 or 3)
end

-- ------------------------------------------------------------------------
-- the talk

-- the form and the tempo, which loses its unit beside a long name
local function title(d)
  text(1, 6, d.form_name, 12)
  local bpm = d.bpm .. " bpm"
  if width(d.form_name) + width(bpm) > 122 then bpm = tostring(d.bpm) end
  text(127, 6, bpm, 4, "r")
end

local function header(d)
  if d.idle then title(d) return end
  local c = d.chord or ""
  text(1, 6, c, 15)
  if d.next_chord then text(width(c) + 5, 6, d.next_chord, 4) end
  if d.nbars and d.bar then text(110, 6, d.bar .. "/" .. d.nbars, 6, "r") end
  text(127, 6, tostring(d.bpm), 3, "r")
end

local function strip(d)
  local st = d.strip
  if not st then return end
  local n = #st.roles
  local w = 128 / n
  for i, who in ipairs(st.roles) do
    local x = math.floor((i - 1) * w + 0.5)
    local x2 = math.floor(i * w + 0.5)
    local l = (who == "norns") and 6 or 2
    if i == st.cur then l = 15 end
    screen.level(l)
    screen.rect(x + 1, 62, math.max(1, x2 - x - 2), 2)
    screen.fill()
  end
end

function V.talk(d, now)
  header(d)
  local t = d.turn
  local you_on = t and not t.pre and t.who == "you"
  local me_on = t and not t.pre and t.who == "norns"
  bubble(QB, you_on and 12 or 4)
  bubble(AB, me_on and 12 or 4)
  local R = d.range
  -- the question
  local q = d.q
  if q and q.notes and #q.notes > 0 then
    bar_lines(QB, q.L)
    if you_on then playhead(QB, t.pos, q.L) end
    phrase(QB, q.notes, q.L, R, function(n)
      if q.heard then return 7 end
      if n.age then return (n.demo and 8 or 10) + 5 * math.exp(-n.age / 0.2) end
      return 7
    end, q.heard and 2 or 3)
  elseif q and you_on then
    bar_lines(QB, q.L)
    playhead(QB, t.pos, q.L)
  elseif d.idle then
    text(69, 19, "you play four bars", 7, "c")
    text(69, 28, "midi, grid or mic", 3, "c")
  end
  -- the answer
  local a = d.a
  if a and a.notes and #a.notes > 0 then
    bar_lines(AB, a.L)
    if me_on and a.pos then playhead(AB, a.pos, a.L) end
    answer(d, now)
  elseif a and me_on then
    bar_lines(AB, a.L)
  elseif d.idle then
    text(57, 46, "the norns answers", 7, "c")
    local w = 0.5 + 0.5 * math.sin(now * 3)
    text(57, 55, "K3: start the band", 6 + 6 * w, "c")
  end
  if a and a.typing then typing(101, 55, now, 9) end
  -- the legends
  if q then legend(q.label or "you", 69, 11, you_on and 15 or 6, "c") end
  if a and a.label then
    local s, s2 = a.label, a.label2
    -- both on one line: "quote:" goes first, then "my", then what follows a comma
    local function wide() return s2 and screen.text_extents(s) + screen.text_extents(s2) > 98 end
    if wide() then s = s:gsub("^quote: (.*)$", '"%1"') end
    if wide() then s2 = s2:gsub("my ", "") end
    if wide() then s = s:gsub(",.*$", "") end
    legend(s, 4, 39, me_on and 15 or 5)
    if s2 then legend(s2, 111, 39, me_on and 10 or 4, "r") end
  elseif d.playing or (a and a.label) then
    legend("norns", 4, 39, me_on and 15 or 5)
  end
  -- whose bars: the count beside the speaker
  if you_on then count("left", t, now) end
  if me_on then count("right", t, now) end
  strip(d)
  -- the count-off
  if d.count then
    screen.level(0)
    screen.rect(30, 9, 68, 46)
    screen.fill()
    screen.level(6)
    screen.rect(30.5, 9.5, 67, 45)
    screen.stroke()
    local c = d.count
    if c.n then
      local s = tostring(c.n)
      local w = Title.cells(s) * 3
      Title.draw(s, 64 - w / 2, 13, 3, function() return 0, -math.floor(3 * math.exp(-c.f * 5)), 15 end)
    end
    for i = 0, c.of - 1 do
      local x = 64 - c.of * 3 + i * 6 + 1
      local l = (i < c.k) and 6 or ((i == c.k) and 15 or 2)
      screen.level(l)
      screen.rect(x, 38, 3, 2)
      screen.fill()
    end
    local first = (t and t.who == "norns") and "the norns first" or "you first"
    text(64, 50, first, 8, "c")
  end
end

-- ------------------------------------------------------------------------
-- the chart

function V.chart(d, now)
  title(d)
  local cells = d.chart or {}
  for i, c in ipairs(cells) do
    local col, row = (i - 1) % 4, (i - 1) // 4
    local x, y = col * 32, 8 + row * 14
    -- the norns' bars lighter; the bar being played fills as it goes
    screen.level((c.who == "norns") and 3 or 1)
    screen.rect(x, y, 31, 13)
    screen.fill()
    if c.cur then
      screen.level(6)
      screen.rect(x, y, math.max(1, math.floor(31 * c.frac + 0.5)), 13)
      screen.fill()
      screen.level(15)
      screen.rect(x + 0.5, y + 0.5, 30, 12)
      screen.stroke()
    end
    local l = c.cur and 15 or ((c.who == "norns") and 12 or 7)
    if #c.syms == 1 then
      text(x + 3, y + 9, c.syms[1], l)
    else
      text(x + 2, y + 6, c.syms[1], l)
      text(x + 29, y + 12, c.syms[2], l, "r")
    end
  end
  -- what was heard and what was said
  local y0 = 8 + math.ceil(#cells / 4) * 14 + 6
  if d.heard then
    text(1, y0, "heard: " .. d.heard, 5)
    text(1, y0 + 7, "said: " .. (d.said or ""), 10)
  else
    text(1, y0, "boldness " .. d.bold .. "%, " .. d.voice, 5)
    text(1, y0 + 7, d.demo and "the demo plays your part" or "you play your part", 8)
  end
end

-- ------------------------------------------------------------------------

function V.message(s)
  -- the whole line: what is written there is not cut in the middle
  screen.level(11)
  screen.rect(0, 0, 128, 8)
  screen.fill()
  text(64, 6, s, 0, "c")
end

function V.draw(d, now)
  screen.clear()
  screen.font_face(1)
  screen.font_size(8)
  screen.line_width(1)
  if d.page == 2 then V.chart(d, now) else V.talk(d, now) end
  if d.msg then V.message(d.msg) end
  screen.update()
end

return V
