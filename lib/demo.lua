-- the demo soloist: it plays your bars as a person would. Phrases with
-- breaths between them, chord tones on the beats, eighths that lean into
-- the next beat, the high notes and the offbeats accented, a little behind
-- the drummer on the beats and with him on the offbeats (as Friberg and
-- Sundstrom measured soloists over a ride cymbal); and now and then it
-- takes up what the norns just said.

local H = include("lib/harmony")

local Dm = {}

local function frac(x) return x - math.floor(x) end

-- rhythm cells: { t, d } in beats from the cell's start; len, its span
Dm.CELLS = {
  { len = 3.5, n = { { 0, .5 }, { .5, .5 }, { 1, .5 }, { 1.5, .5 }, { 2, .5 }, { 2.5, 1 } } },
  { len = 4, n = { { .5, .5 }, { 1, .5 }, { 1.5, .5 }, { 2, .5 }, { 2.5, .5 }, { 3, 1 } } },
  { len = 3, n = { { 0, 1 }, { 1, .5 }, { 1.5, .5 }, { 2, 1 } } },
  { len = 3, n = { { 0, 1 / 3 }, { 1 / 3, 1 / 3 }, { 2 / 3, 1 / 3 }, { 1, .5 }, { 1.5, .5 }, { 2, 1 } } },
  { len = 4, n = { { .5, .5 }, { 1, 1 }, { 2.5, .5 }, { 3, 1 } } },
  { len = 3, n = { { 0, .5 }, { .5, 2.5 } } },
  { len = 2.5, n = { { 0, 1.5 }, { 1.5, 1 } } },
  { len = 4, n = { { 0, .5 }, { .5, .5 }, { 1, .5 }, { 1.5, 1.5 }, { 3, .5 }, { 3.5, .5 } } },
  { len = 2.5, n = { { .5, .5 }, { 1, .5 }, { 1.5, 1 } } },
  { len = 4.5, n = { { 0, .5 }, { .5, .5 }, { 1, .5 }, { 1.5, .5 }, { 2, .5 }, { 2.5, .5 }, { 3, .5 }, { 3.5, 1 } } },
}

local CONTOURS = { "down", "down", "updown", "updown", "up", "zig" }

local function dir_at(c, x)
  if c == "down" then return -1 end
  if c == "up" then return 1 end
  if c == "updown" then return (x < 0.5) and 1 or -1 end
  return (math.floor(x * 6) % 2 == 0) and 1 or -1
end

-- ctx: L, chord_at(t), rng, bpm, center, lo, hi, motif (the norns' last),
-- last (this soloist's last phrase)
function Dm.phrase(ctx)
  local rng = ctx.rng
  local out = {}
  local L = ctx.L
  local t = ({ 0, 0, 0.5, 1 })[math.floor(rng() * 4) + 1]
  local cur = ctx.center + math.floor(rng() * 7) - 3
  local took = false
  -- the norns' motif, taken up: its rhythm and its intervals, from a
  -- chord tone of the chord here
  if ctx.motif and #ctx.motif.notes >= 3 and rng() < (ctx.take_p or 0.45) then
    local first = ctx.motif.notes[1].p
    local ch = ctx.chord_at(t)
    local base = H.snap(cur, ch, "tone")
    for _, n in ipairs(ctx.motif.notes) do
      local tt = t + n.t
      if tt < L - 1 then
        local c2 = ctx.chord_at(tt)
        out[#out + 1] = { t = tt, d = n.d, p = H.snap(base + n.p - first, c2, "scale"), took = true }
      end
    end
    if #out > 0 then
      took = true
      local e = out[#out]
      t = math.ceil((e.t + e.d + 0.5) * 2) / 2 + ((rng() < 0.5) and 0.5 or 1)
      cur = e.p
    end
  end
  local last_cell
  while t < L - 2 do
    local cell
    if last_cell and rng() < 0.25 then cell = last_cell
    else cell = Dm.CELLS[math.floor(rng() * #Dm.CELLS) + 1] end
    if t + cell.len > L - 0.5 then
      -- the shortest cell that fits, or the end of the phrase
      local fit
      for _, c in ipairs(Dm.CELLS) do
        if t + c.len <= L - 0.5 and (not fit or c.len > fit.len) then fit = c end
      end
      if not fit then break end
      cell = fit
    end
    last_cell = cell
    local contour = CONTOURS[math.floor(rng() * #CONTOURS) + 1]
    -- high notes come down, low ones go up
    if cur > ctx.center + 6 and contour == "up" then contour = "down" end
    if cur < ctx.center - 6 and contour == "down" then contour = "up" end
    local prev = nil
    for k, cn in ipairs(cell.n) do
      local pos = t + cn[1]
      local ch = ctx.chord_at(pos)
      local dir = dir_at(contour, (k - 1) / math.max(1, #cell.n - 1))
      if prev and prev > ctx.hi - 3 then dir = -1 end
      if prev and prev < ctx.lo + 3 then dir = 1 end
      local p
      local on = frac(pos + 1e-4) < 0.02
      local trip = math.abs(frac(cn[1] * 3 + 1e-4)) < 0.02 and frac(cn[1] * 2 + 1e-4) > 0.02
      if not prev then
        p = H.snap(cur + dir * 2, ch, "tone")
      elseif on then
        p = H.next_tone(prev, dir, ch)
        if math.abs(p - prev) > 5 then p = H.step(prev, dir, ch) end
      elseif trip then
        p = H.step(prev, dir, ch)
      else
        -- an offbeat: a step of the scale, or the half step that leads to
        -- the chord tone on the next beat
        local nxt = cell.n[k + 1]
        if nxt and frac(t + nxt[1] + 1e-4) < 0.02 and rng() < 0.3 then
          local ch2 = ctx.chord_at(t + nxt[1])
          local target = H.next_tone(prev, dir, ch2)
          p = target - dir
          if p == prev then p = H.step(prev, dir, ch) end
        else
          p = H.step(prev, dir, ch)
          if rng() < 0.15 then p = H.step(p, dir, ch) end
        end
      end
      if k == #cell.n then p = H.snap(p, ch, "tone") end
      out[#out + 1] = { t = pos, d = cn[2], p = p }
      prev = p
    end
    cur = prev or cur
    t = t + cell.len + ({ 0.5, 1, 1, 1.5, 2 })[math.floor(rng() * 5) + 1]
  end
  -- the touch: velocities and the time against the drummer
  local lay = util.clamp(0.03 * 150 / (ctx.bpm or 120), 0.01, 0.045)
  local top = 0
  for _, n in ipairs(out) do top = math.max(top, n.p) end
  for i, n in ipairs(out) do
    local v = 0.62
    local f = frac(n.t + 1e-4)
    if f > 0.4 and f < 0.6 then v = v + 0.09 end
    if n.p == top then v = v + 0.12 end
    local inside = out[i - 1] and out[i + 1] and (out[i + 1].t - n.t) <= 0.5 and (n.t - out[i - 1].t) <= 0.5
    if inside and f < 0.02 and rng() < 0.18 then v = 0.36 end
    if not out[i + 1] or out[i + 1].t - n.t > 1.4 then v = v - 0.06 end
    n.v = util.clamp(v + (rng() - 0.5) * 0.08, 0.25, 1)
    local g = (rng() + rng() + rng() - 1.5) * 0.008
    n.dt = ((f < 0.02) and lay or (lay * 0.15)) + g
    -- legato eighths, the longer notes held a little less
    local nx = out[i + 1]
    if nx then n.d = math.min(n.d, (nx.t - n.t) * ((n.d <= 0.5) and 0.95 or 0.85)) end
  end
  return out, took
end

return Dm
