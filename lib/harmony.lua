-- the ground: the forms (chord charts), the chords' tones and scales, and
-- how a note is fitted to the chord under it.

local H = {}

local NAMES = { "C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B" }
H.NAMES = NAMES
local PC = { C = 0, D = 2, E = 4, F = 5, G = 7, A = 9, B = 11 }

-- each quality: its chord tones, the scale it is played with, how it is
-- written, and its mode (which quotations and licks suit it)
H.Q = {
  ["7"]     = { tones = { 0, 4, 7, 10 }, scale = { 0, 2, 4, 5, 7, 9, 10 }, sym = "7", mode = "dom" },
  ["7alt"]  = { tones = { 0, 4, 10, 8, 3 }, scale = { 0, 1, 3, 4, 6, 8, 10 }, sym = "7alt", mode = "dom" },
  ["m7"]    = { tones = { 0, 3, 7, 10 }, scale = { 0, 2, 3, 5, 7, 9, 10 }, sym = "m7", mode = "minor" },
  -- a minor seventh heard as phrygian: the ii of a dorian vamp
  ["m7p"]   = { tones = { 0, 3, 7, 10 }, scale = { 0, 1, 3, 5, 7, 8, 10 }, sym = "m7", mode = "minor" },
  ["maj7"]  = { tones = { 0, 4, 7, 11 }, scale = { 0, 2, 4, 5, 7, 9, 11 }, sym = "maj7", mode = "major" },
  ["6"]     = { tones = { 0, 4, 7, 9 }, scale = { 0, 2, 4, 5, 7, 9, 11 }, sym = "6", mode = "major" },
  ["m6"]    = { tones = { 0, 3, 7, 9 }, scale = { 0, 2, 3, 5, 7, 9, 11 }, sym = "m6", mode = "minor" },
  ["m7b5"]  = { tones = { 0, 3, 6, 10 }, scale = { 0, 2, 3, 5, 6, 8, 10 }, sym = "m7b5", mode = "minor" },
  ["dim7"]  = { tones = { 0, 3, 6, 9 }, scale = { 0, 2, 3, 5, 6, 8, 9, 11 }, sym = "dim", mode = "minor" },
}

-- the forms. A bar is one chord, or two (two beats each).
H.FORMS = {
  { id = "blues", name = "blues in F", short = "blues", key = 5, quality = "",
    chart = { "F7", "Bb7", "F7", "Cm7 F7", "Bb7", "Bdim7", "F7", "Am7 D7", "Gm7", "C7", "F7 D7", "Gm7 C7" } },
  { id = "minor", name = "minor blues in C", short = "minor blues", key = 0, quality = "m",
    chart = { "Cm7", "Fm7", "Cm7", "Cm7", "Fm7", "Fm7", "Cm7", "Cm7", "Ab7", "G7alt", "Cm7", "Dm7b5 G7alt" } },
  -- rhythm changes, as this script's own: a tritone substitute in the
  -- third bar, a backdoor dominant in the sixth, ii-Vs on the bridge
  { id = "rhythm", name = "rhythm changes in Bb", short = "rhythm", key = 10, quality = "",
    chart = {
      "Bb6 G7", "Cm7 F7", "Dm7 Db7", "Cm7 F7", "Fm7 Bb7", "Eb6 Ab7", "Dm7 G7", "Cm7 F7",
      "Bb6 G7", "Cm7 F7", "Dm7 Db7", "Cm7 F7", "Fm7 Bb7", "Eb6 Ab7", "Cm7 F7", "Bb6",
      "Am7 D7", "D7", "Dm7 G7", "G7", "Gm7 C7", "C7", "Cm7", "F7",
      "Bb6 G7", "Cm7 F7", "Dm7 Db7", "Cm7 F7", "Fm7 Bb7", "Eb6 Ab7", "Cm7 F7", "Bb6" } },
  { id = "modal", name = "modal vamp in D dorian", short = "D dorian", key = 2, quality = "m", modal = true,
    chart = { "Dm7", "Dm7", "Em7p", "Dm7", "Dm7", "Dm7", "Em7p", "Em7p" } },
}

local function parse_chord(s)
  local l = s:sub(1, 1)
  local root = PC[l]
  local rest = s:sub(2)
  if rest:sub(1, 1) == "b" then root = root - 1; rest = rest:sub(2)
  elseif rest:sub(1, 1) == "#" then root = root + 1; rest = rest:sub(2) end
  assert(H.Q[rest], "unknown chord quality " .. s)
  return { root = root % 12, q = rest }
end

for i, f in ipairs(H.FORMS) do
  f.index = i
  f.bars = {}
  for b, txt in ipairs(f.chart) do
    local chords = {}
    for w in txt:gmatch("%S+") do chords[#chords + 1] = parse_chord(w) end
    -- one chord: the bar; two: two beats each
    for k, c in ipairs(chords) do c.at = (k - 1) * 4 / #chords end
    f.bars[b] = chords
  end
end

H.transpose = 0

-- the chord of bar fb (1-based in the form), beat x (0-4) in it
function H.chord(form, fb, x)
  local bar = form.bars[(fb - 1) % #form.bars + 1]
  local c = bar[1]
  for _, k in ipairs(bar) do if (x or 0) >= k.at - 1e-6 then c = k end end
  return { root = (c.root + H.transpose) % 12, q = c.q, at = c.at }
end

function H.sym(c)
  if not c then return "" end
  return NAMES[c.root + 1] .. H.Q[c.q].sym
end

function H.form_name(form)
  local key = (form.key + H.transpose) % 12
  local base = form.name:gsub(" in %a+$", "")
  if form.modal then return "modal vamp in " .. NAMES[key + 1] .. " dorian" end
  return base .. " in " .. NAMES[key + 1]
end

function H.mode(c) return H.Q[c.q].mode end

-- ------------------------------------------------------------------------
-- pitches

local function has(list, pc)
  for _, x in ipairs(list) do if x == pc then return true end end
  return false
end

function H.is_tone(p, c) return has(H.Q[c.q].tones, (p - c.root) % 12) end
function H.in_scale(p, c) return has(H.Q[c.q].scale, (p - c.root) % 12) end

-- the nearest pitch whose class is in the set (dir: which way to lean on a
-- tie, or which way to go when only that way is wanted)
local function nearest(p, c, set, dir)
  local best, bd = p, 99
  for d = 0, 6 do
    for _, s in ipairs({ 1, -1 }) do
      local q = p + d * s
      if has(set, (q - c.root) % 12) then
        local cost = d + ((dir and s ~= dir) and 0.25 or 0)
        if cost < bd then best, bd = q, cost end
      end
    end
    if bd < d + 1 then break end
  end
  return best
end

-- kind: "tone" (a chord tone) or "scale"
function H.snap(p, c, kind, dir)
  p = math.floor(p + 0.5)
  local qq = H.Q[c.q]
  return nearest(p, c, (kind == "tone") and qq.tones or qq.scale, dir)
end

-- k steps of the chord's scale from p (p first brought onto it)
function H.step(p, k, c)
  p = H.snap(p, c, "scale")
  local dir = (k >= 0) and 1 or -1
  for _ = 1, math.abs(k) do
    repeat p = p + dir until H.in_scale(p, c)
  end
  return p
end

-- the next chord tone above (dir 1) or below (dir -1) p, p excluded
function H.next_tone(p, dir, c)
  local q = p
  repeat q = q + dir until H.is_tone(q, c)
  return q
end

-- the guide tones: the third and the seventh
function H.guide(c)
  local t = H.Q[c.q].tones
  local third, seventh = t[2], t[4]
  for _, x in ipairs(t) do
    if x == 3 or x == 4 then third = x end
    if x == 9 or x == 10 or x == 11 then seventh = x end
  end
  return { (c.root + third) % 12, (c.root + seventh) % 12 }
end

-- the chord's tones as pitches in [lo, hi]
function H.tones_in(c, lo, hi)
  local out = {}
  for p = lo, hi do if H.is_tone(p, c) then out[#out + 1] = p end end
  return out
end

function H.hz(p) return 440 * 2 ^ ((p - 69) / 12) end

return H
