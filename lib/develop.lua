-- the answer. What the player said is heard as notes (pitch, onset and
-- length in beats, on a straight grid: the swing is put back when the
-- answer is played), analysed (contour, cells, motif, register, density),
-- and developed by one device, then fitted to the chords under the answer.
--
-- A phrase: { notes = { { t, d, p, v }, ... } sorted by t, L = beats }.
-- The answer's notes also keep where they came from: src (the question's
-- note), gt and gp (where the device alone put them, before the harmony
-- moved them), for the screen to show the answer growing out of the
-- question.

local H = include("lib/harmony")

local D = {}

local function sign(x) return (x > 0) and 1 or ((x < 0) and -1 or 0) end
local function frac(x) return x - math.floor(x) end

-- ------------------------------------------------------------------------
-- hearing

function D.analyse(q)
  local ns = q.notes
  local a = { n = #ns, L = q.L, cells = {}, iv = {} }
  if #ns == 0 then return a end
  local lo, hi, sum, off = 128, 0, 0, 0
  for _, n in ipairs(ns) do
    lo, hi, sum = math.min(lo, n.p), math.max(hi, n.p), sum + n.p
    if frac(n.t) > 0.2 then off = off + 1 end
  end
  a.lo, a.hi, a.mean = lo, hi, sum / #ns
  a.offbeat = off / #ns
  a.first = ns[1].t
  a.last = ns[#ns].t + ns[#ns].d
  a.span = a.last - a.first
  a.density = #ns / math.max(1, a.span)
  a.min_ioi = 99
  for i = 2, #ns do
    a.iv[i - 1] = ns[i].p - ns[i - 1].p
    a.min_ioi = math.min(a.min_ioi, ns[i].t - ns[i - 1].t)
  end
  -- the cells: the breaths between the notes
  local cur = { 1 }
  for i = 2, #ns do
    local gap = ns[i].t - (ns[i - 1].t + ns[i - 1].d)
    if gap >= 0.6 or ns[i].t - ns[i - 1].t >= 1.75 then
      a.cells[#a.cells + 1] = cur
      cur = { i }
    else
      cur[#cur + 1] = i
    end
  end
  a.cells[#a.cells + 1] = cur
  -- the motif: the first cell of three notes or more, its first notes
  -- within two and a half beats
  for _, c in ipairs(a.cells) do
    if #c >= 3 then
      local m = { c[1] }
      for k = 2, #c do
        if ns[c[k]].t - ns[c[1]].t < 2.5 or #m < 3 then m[#m + 1] = c[k] end
      end
      a.motif = m
      break
    end
  end
  if not a.motif then
    a.motif = {}
    for i = 1, math.min(3, #ns) do a.motif[i] = i end
  end
  -- the tail: what was said last (the last cell's last notes)
  local lc = a.cells[#a.cells]
  if #lc >= 3 then
    a.tail = {}
    for k = math.max(1, #lc - 3), #lc do a.tail[#a.tail + 1] = lc[k] end
    while #a.tail > 2 and ns[a.tail[#a.tail]].t - ns[a.tail[1]].t > 2 do table.remove(a.tail, 1) end
  end
  -- the contour's shape
  local imax, imin = 1, 1
  for i, n in ipairs(ns) do
    if n.p > ns[imax].p then imax = i end
    if n.p < ns[imin].p then imin = i end
  end
  local turns = 0
  for i = 2, #a.iv do
    if sign(a.iv[i]) ~= 0 and sign(a.iv[i - 1]) ~= 0 and sign(a.iv[i]) ~= sign(a.iv[i - 1]) then turns = turns + 1 end
  end
  local p1, pn = ns[1].p, ns[#ns].p
  local mid = function(i) return i > #ns * 0.2 and i < #ns * 0.8 end
  if #ns < 3 then a.shape = (pn > p1) and "rising" or ((pn < p1) and "falling" or "level")
  elseif #a.iv >= 4 and turns >= #a.iv * 0.6 then a.shape = "zigzag"
  elseif mid(imax) and ns[imax].p - math.max(p1, pn) >= 3 then a.shape = "arch"
  elseif mid(imin) and math.min(p1, pn) - ns[imin].p >= 3 then a.shape = "valley"
  elseif pn - p1 >= 3 then a.shape = "rising"
  elseif p1 - pn >= 3 then a.shape = "falling"
  else a.shape = "level" end
  -- a riff: three notes whose intervals come back
  local seen = {}
  for i = 1, #a.iv - 1 do
    local k = a.iv[i] .. "," .. a.iv[i + 1]
    seen[k] = (seen[k] or 0) + 1
    if seen[k] >= 2 then a.riff = true end
  end
  return a
end

-- how far a phrase takes up a motif (at the best place: intervals within
-- a semitone and the same way, the same rhythm), 0 to 1; a short motif
-- counts only when it is all there
function D.similar(q, motif)
  if not motif or #motif.notes < 3 or #q.notes < 3 then return 0 end
  local mn, qn = motif.notes, q.notes
  local k = #mn - 1
  local best = 0
  for o = 0, #qn - #mn do
    local m = 0
    for i = 1, k do
      local x = qn[o + i + 1].p - qn[o + i].p
      local y = mn[i + 1].p - mn[i].p
      local rx = qn[o + i + 1].t - qn[o + i].t
      local ry = mn[i + 1].t - mn[i].t
      if math.abs(x - y) <= 1 and sign(x) == sign(y) and math.abs(rx - ry) < 0.26 then m = m + 1 end
    end
    local s = m / k
    if k <= 3 and m < k then s = s * 0.6 end
    best = math.max(best, s)
  end
  return best
end

-- ------------------------------------------------------------------------
-- quotations (public domain tunes) and licks (this script's own), in
-- semitones from the chord's root: { t, d, semitones } in beats

D.QUOTES = {
  { name = "frere jacques", mode = "major", n = { { 0, 1, 0 }, { 1, 1, 2 }, { 2, 1, 4 }, { 3, 1, 0 }, { 4, 1, 4 }, { 5, 1, 5 }, { 6, 2, 7 } } },
  { name = "mary's lamb", mode = "major", n = { { 0, 1, 4 }, { 1, 1, 2 }, { 2, 1, 0 }, { 3, 1, 2 }, { 4, 1, 4 }, { 5, 1, 4 }, { 6, 2, 4 } } },
  { name = "twinkle", mode = "major", n = { { 0, 1, 0 }, { 1, 1, 0 }, { 2, 1, 7 }, { 3, 1, 7 }, { 4, 1, 9 }, { 5, 1, 9 }, { 6, 2, 7 } } },
  { name = "ode to joy", mode = "major", n = { { 0, 1, 4 }, { 1, 1, 4 }, { 2, 1, 5 }, { 3, 1, 7 }, { 4, 1, 7 }, { 5, 1, 5 }, { 6, 1, 4 }, { 7, 1, 2 } } },
  { name = "auld lang syne", mode = "major", n = { { 0, 1, -5 }, { 1, 1.5, 0 }, { 2.5, 0.5, 0 }, { 3, 1, 0 }, { 4, 1, 4 }, { 5, 1.5, 2 }, { 6.5, 0.5, 0 }, { 7, 1, 2 } } },
  { name = "jingle bells", mode = "major", n = { { 0, 1, 4 }, { 1, 1, 4 }, { 2, 2, 4 }, { 4, 1, 4 }, { 5, 1, 4 }, { 6, 2, 4 }, { 8, 1, 4 }, { 9, 1, 7 }, { 10, 1.5, 0 }, { 11.5, 0.5, 2 }, { 12, 2, 4 } } },
  { name = "habanera", mode = "minor", n = { { 0, 0.75, 12 }, { 0.75, 0.25, 11 }, { 1, 0.5, 10 }, { 1.5, 0.5, 10 }, { 2, 0.75, 9 }, { 2.75, 0.25, 8 }, { 3, 0.5, 7 }, { 3.5, 0.5, 7 } } },
  { name = "mountain king", mode = "minor", n = { { 0, 0.5, 0 }, { 0.5, 0.5, 2 }, { 1, 0.5, 3 }, { 1.5, 0.5, 5 }, { 2, 0.5, 7 }, { 2.5, 0.5, 3 }, { 3, 1, 7 }, { 4, 0.5, 6 }, { 4.5, 0.5, 2 }, { 5, 1, 6 }, { 6, 0.5, 5 }, { 6.5, 0.5, 1 }, { 7, 1, 5 } } },
  { name = "funeral march", mode = "minor", n = { { 0, 1, 0 }, { 1, 0.75, 0 }, { 1.75, 0.25, 0 }, { 2, 1, 0 }, { 3, 0.75, 3 }, { 3.75, 0.25, 2 }, { 4, 0.75, 2 }, { 4.75, 0.25, 0 }, { 5, 0.75, 0 }, { 5.75, 0.25, -1 }, { 6, 1.5, 0 } } },
}

D.LICKS = {
  { mode = "dom", n = { { 0, 0.5, 3 }, { 0.5, 0.5, 4 }, { 1, 0.5, 7 }, { 1.5, 0.5, 9 }, { 2, 0.5, 10 }, { 2.5, 0.5, 9 }, { 3, 1, 7 } } },
  { mode = "dom", n = { { 0, 0.5, 12 }, { 0.5, 0.5, 11 }, { 1, 0.5, 10 }, { 1.5, 0.5, 9 }, { 2, 0.5, 7 }, { 2.5, 0.5, 5 }, { 3, 0.5, 4 }, { 3.5, 0.5, 2 }, { 4, 1, 0 } } },
  { mode = "dom", n = { { 0, 0.5, 0 }, { 0.5, 0.5, 4 }, { 1, 0.5, 7 }, { 1.5, 0.5, 10 }, { 2, 0.5, 14 }, { 2.5, 0.5, 10 }, { 3, 1, 7 } } },
  { mode = "dom", n = { { 0.5, 0.5, 10 }, { 1, 0.5, 7 }, { 2.5, 0.5, 10 }, { 3, 1, 7 } } },
  { mode = "major", n = { { 0, 0.5, 7 }, { 0.5, 0.5, 5 }, { 1, 0.5, 2 }, { 1.5, 0.5, 3 }, { 2, 1.5, 4 } } },
  { mode = "major", n = { { 0, 1 / 3, 2 }, { 1 / 3, 1 / 3, 0 }, { 2 / 3, 1 / 3, -1 }, { 1, 0.5, 0 }, { 1.5, 0.5, 4 }, { 2, 1, 7 } } },
  { mode = "minor", n = { { 0, 0.5, 0 }, { 0.5, 0.5, 3 }, { 1, 0.5, 7 }, { 1.5, 0.5, 10 }, { 2, 0.5, 14 }, { 2.5, 0.5, 12 }, { 3, 0.5, 10 }, { 3.5, 0.5, 9 }, { 4, 1, 7 } } },
  { mode = "minor", n = { { 0, 0.5, 7 }, { 0.5, 0.5, 6 }, { 1, 0.5, 5 }, { 1.5, 0.5, 3 }, { 2, 1.5, 0 } } },
  { mode = "minor", n = { { 0, 1 / 3, 2 }, { 1 / 3, 1 / 3, 0 }, { 2 / 3, 1 / 3, -1 }, { 1, 0.5, 0 }, { 1.5, 0.5, 3 }, { 2, 1, 7 } } },
}

-- ------------------------------------------------------------------------
-- fitting an answer to the chords under it

-- beats one and three, or a long note on a beat
function D.strong(n)
  local f = frac(n.t + 1e-4)
  if f > 0.02 then return false end
  return (math.floor(n.t + 1e-4) % 2 == 0) or n.d >= 0.9
end

-- a note to keep off a strong beat: the fourth over a major chord or a
-- dominant, the major seventh over a dominant
local function avoid(p, c)
  local r = (p - c.root) % 12
  local m = H.mode(c)
  if (m == "dom" or m == "major") and r == 5 then return true end
  if m == "dom" and r == 11 then return true end
  return false
end

function D.fit(ns, ctx)
  table.sort(ns, function(x, y) return x.t < y.t end)
  if #ns == 0 then return 0 end
  -- the register: the whole phrase moved by octaves toward the voice's middle
  local sum = 0
  for _, n in ipairs(ns) do sum = sum + n.gp end
  local mean, shift = sum / #ns, 0
  while mean + shift > ctx.center + 7 do shift = shift - 12 end
  while mean + shift < ctx.center - 7 do shift = shift + 12 end
  for _, n in ipairs(ns) do
    n.gp = n.gp + shift
    if n.p then n.p = n.p + shift end
  end
  -- each note onto the harmony under it
  local prev
  for i, n in ipairs(ns) do
    local ch = ctx.chord_at(n.t)
    local strong = D.strong(n) or (i == #ns and not n.fixed)
    local p
    if n.fixed then
      p = n.p or math.floor(n.gp + 0.5)
    elseif n.keep then
      p = n.p or H.snap(n.gp, ch, "scale")
      if strong and avoid(p, ch) then p = H.snap(p, ch, "tone") end
    else
      local dir = prev and sign(n.gp - prev.gp) or nil
      p = H.snap(n.gp, ch, strong and "tone" or "scale", (dir ~= 0) and dir or nil)
      -- motion kept where there was motion
      if prev then
        local want = sign(n.gp - prev.gp)
        if want ~= 0 and sign(p - prev.p) ~= want then
          p = strong and H.next_tone(prev.p, want, ch) or H.step(prev.p, want, ch)
          if math.abs(p - prev.p) > 7 then p = H.step(prev.p, want, ch) end
        end
      end
    end
    n.p = p
    prev = n
  end
  -- lone notes out of the voice's range: an octave
  for _, n in ipairs(ns) do
    while n.p > ctx.hi do n.p = n.p - 12 end
    while n.p < ctx.lo do n.p = n.p + 12 end
  end
  -- a weak eighth before a chord tone on the beat: sometimes its half-step
  -- neighbour, as bebop leans into the beat
  for i = 1, #ns - 1 do
    local n, m = ns[i], ns[i + 1]
    if not (n.fixed or n.keep) and not D.strong(n) and D.strong(m) and m.t - n.t <= 0.55
      and math.abs(n.p - m.p) <= 3 and n.p ~= m.p and ctx.rng() < 0.2 + 0.4 * ctx.bold then
      n.p = m.p + ((n.p < m.p) and -1 or 1)
      n.approach = true
    end
  end
  -- no two notes at once; nothing past the end
  for i, n in ipairs(ns) do
    local nx = ns[i + 1]
    if nx then n.d = math.max(0.12, math.min(n.d, nx.t - n.t)) end
    n.d = math.max(0.12, math.min(n.d, ctx.L - 0.2 - n.t))
  end
  return shift
end

-- ------------------------------------------------------------------------
-- the devices. Each takes the analysis a, the question q, the context and
-- the room it may fill (beats), and returns notes, a label, and how the
-- screen may show the derivation (fx)

local function note(n, i, t, gp, extra)
  local o = { t = t, d = n.d, v = n.v, gp = gp, gt = t, src = i }
  if extra then for k, x in pairs(extra) do o[k] = x end end
  return o
end

local DEV = {}

-- the same rhythm, other notes: the contour kept or turned over, the
-- steps changed, a different first note
function DEV.imitation(a, q, ctx, room)
  local ns, out = q.notes, {}
  local flip = ctx.rng() < 0.3 + 0.3 * ctx.bold
  local p = ns[1].p + ((ctx.rng() < 0.5) and 3 or -4)
  for i, n in ipairs(ns) do
    if n.t >= room then break end
    if i > 1 then
      local iv = n.p - ns[i - 1].p
      local s = sign(iv) * (flip and -1 or 1)
      local m = math.abs(iv)
      local size = (m >= 8) and 6 or ((m >= 5) and 4 or ((m >= 1) and ((ctx.rng() < 0.5) and 1 or 2) or 0))
      if s == 0 and ctx.rng() < 0.3 * ctx.bold then s, size = (ctx.rng() < 0.5) and 1 or -1, 2 end
      p = p + s * size
    end
    out[#out + 1] = note(n, i, n.t, p)
  end
  return out, "rhythm, new notes", { kind = "rhythm" }
end

-- the motif repeated, each time k steps of the scale higher (or lower),
-- following the changes
function DEV.sequence(a, q, ctx, room, motif_idx, kforce, t_off)
  local ns = q.notes
  local m = motif_idx or a.motif
  local m0 = ns[m[1]].t
  local m1 = ns[m[#m]].t + ns[m[#m]].d
  local len = m1 - m0
  local span = 4
  for _, s in ipairs({ 1, 1.5, 2, 3, 4 }) do
    if s >= len + 0.2 then span = s; break end
  end
  local start = t_off or ((m0 >= 2) and frac(m0) or m0)
  local ks = { 2, -2, 1, -1, 2, 1 }
  local k = kforce or ks[math.floor(ctx.rng() * #ks) + 1]
  if a.mean and a.mean > ctx.center + 4 and k > 0 then k = -k end
  if a.mean and a.mean < ctx.center - 4 and k < 0 then k = -k end
  local out = {}
  local c = 0
  while c < 4 and start + c * span + 0.2 < room do
    for j, i in ipairs(m) do
      local n = ns[i]
      local t = start + c * span + (n.t - m0)
      if t < room then
        local ch = ctx.chord_at(t)
        local p = H.step(n.p, k * c, ch)
        out[#out + 1] = note(n, i, t, n.p + k * c * 1.75, { p = p, keep = true, copy = c })
      end
    end
    c = c + 1
  end
  return out, string.format("sequence %+d", k), { kind = "shift", span = span, k = k, copies = c, m0 = m0, start = start }
end

-- the phrase mirrored: each interval turned over around its first note
function DEV.inversion(a, q, ctx, room)
  local ns, out = q.notes, {}
  local axis = ns[1].p
  for i, n in ipairs(ns) do
    if n.t >= room then break end
    out[#out + 1] = note(n, i, n.t, 2 * axis - n.p)
  end
  return out, "inversion", { kind = "mirror", axis = axis }
end

-- the notes backwards, on the same rhythm
function DEV.retrograde(a, q, ctx, room)
  local ns, out = q.notes, {}
  local k = 0
  for i, n in ipairs(ns) do if n.t < room then k = i end end
  for i = 1, k do
    local src = k + 1 - i
    out[#out + 1] = note(ns[i], src, ns[i].t, ns[src].p)
  end
  return out, "retrograde", { kind = "reverse" }
end

-- the phrase moved by an eighth or a beat: its accents fall elsewhere
function DEV.displace(a, q, ctx, room)
  local ns, out = q.notes, {}
  local dt = (ctx.rng() < 0.55) and 0.5 or 1
  if a.offbeat > 0.6 then dt = 0.5 end
  for i, n in ipairs(ns) do
    local t = n.t + dt
    if t < room then out[#out + 1] = note(n, i, t, n.p, { gt = n.t + dt }) end
  end
  return out, (dt == 0.5) and "displaced 1/8" or "displaced 1 beat", { kind = "slide", dt = dt }
end

-- its first half, twice as slow
function DEV.augment(a, q, ctx, room)
  local ns, out = q.notes, {}
  local t0 = ns[1].t
  local s0 = frac(t0)
  for i, n in ipairs(ns) do
    local t = s0 + (n.t - t0) * 2
    if t + 0.1 >= room then break end
    out[#out + 1] = note(n, i, t, n.p, { d = n.d * 2 })
  end
  return out, "augmentation", { kind = "stretch", f = 2, t0 = t0, s0 = s0 }
end

-- twice as fast, and again a step higher
function DEV.diminish(a, q, ctx, room)
  local ns, out = q.notes, {}
  local t0 = ns[1].t
  local s0 = frac(t0)
  local half = (a.last - t0) / 2
  local gap = math.max(1, math.ceil(half + 0.5))
  for c = 0, 1 do
    for i, n in ipairs(ns) do
      local t = s0 + c * gap + (n.t - t0) / 2
      if t + 0.1 < room then
        local ch = ctx.chord_at(t)
        out[#out + 1] = note(n, i, t, n.p + c * 1.75, { d = n.d / 2, p = H.step(n.p, c, ch), keep = true, copy = c })
      end
    end
  end
  return out, "diminution", { kind = "squeeze", f = 0.5, t0 = t0, s0 = s0, gap = gap }
end

-- what was said last, taken up and repeated as a riff (a beat and a half
-- apart when it is short: across the bar), moved onto each chord
function DEV.fragment(a, q, ctx, room)
  local ns = q.notes
  local fr = a.tail or a.motif
  local f0 = ns[fr[1]].t
  local fend = ns[fr[#fr]].t + ns[fr[#fr]].d
  local len = math.max(0.5, ns[fr[#fr]].t - f0 + 0.5)
  local period = (len <= 1.25) and 1.5 or ((len <= 1.75) and 2 or 3)
  local start = frac(f0)
  local out = {}
  local c = 0
  while c < 6 and start + c * period + len <= room + 0.01 do
    local t_head = start + c * period
    local ch = ctx.chord_at(t_head)
    local head = ns[fr[1]].p
    local off = H.snap(head, ch, "tone") - head
    for j, i in ipairs(fr) do
      local n = ns[i]
      local t = t_head + (n.t - f0)
      local ex = { copy = c }
      if j == #fr then ex.d = math.min(n.d, period - (n.t - f0)) end
      out[#out + 1] = note(n, i, t, n.p + off, ex)
    end
    c = c + 1
  end
  if #out > 0 then out[#out].d = math.max(out[#out].d, 1) end
  return out, "fragment x" .. c, { kind = "frag", f0 = f0, period = period, reps = c, start = start, idx = fr }
end

D.DEV = DEV
D.KINDS = { "imitation", "sequence", "inversion", "retrograde", "displace", "augment", "diminish", "fragment" }

-- a quotation, or a lick, on the chord where it starts
local function written(list, ctx, t0, room, pick)
  local ch = ctx.chord_at(t0)
  local m = H.mode(ch)
  local want = (m == "minor") and "minor" or "major"
  local fits = {}
  for _, x in ipairs(list) do
    if x.mode == want or x.mode == m or (want == "major" and x.mode == "dom" and m == "dom") then fits[#fits + 1] = x end
  end
  if #fits == 0 then fits = list end
  local x = pick or fits[math.floor(ctx.rng() * #fits) + 1]
  -- the tonic in the octave that puts the tune in the voice's middle
  local sum = 0
  for _, n in ipairs(x.n) do sum = sum + n[3] end
  local mean = sum / #x.n
  local tonic = ch.root
  while tonic + mean < ctx.center - 6 do tonic = tonic + 12 end
  while tonic + mean > ctx.center + 6 do tonic = tonic - 12 end
  local out = {}
  for _, n in ipairs(x.n) do
    local t = t0 + n[1]
    if t + 0.1 < room then
      out[#out + 1] = { t = t, d = n[2], v = 0.75, gp = tonic + n[3], gt = t, p = tonic + n[3], fixed = true }
    end
  end
  return out, x
end

-- ------------------------------------------------------------------------
-- the answer

local function weights(a, ctx, took)
  local b = ctx.bold
  local w = {
    imitation = 1.0 + 0.6 * b,
    sequence = 1.2,
    inversion = 0.6 + 0.8 * b,
    retrograde = 0.15 + 0.5 * b,
    displace = 0.9 - 0.4 * b,
    augment = (a.span < ctx.L * 0.7) and 0.8 or 0.4,
    diminish = (a.min_ioi >= 0.5 and a.span >= 2) and 0.8 or 0,
    fragment = a.tail and (a.riff and 1.4 or 0.9) or 0.3,
  }
  if a.density > 2.2 then w.augment = w.augment * 2; w.diminish = 0 end
  if a.n <= 4 then w.sequence = w.sequence * 1.6; w.fragment = w.fragment * 1.3; w.augment = w.augment * 0.5 end
  if took then w.sequence = w.sequence * 2; w.fragment = w.fragment * 1.5 end
  if ctx.last_kind and w[ctx.last_kind] then w[ctx.last_kind] = 0 end
  return w
end

local function choose(w, rng)
  local tot = 0
  for _, k in ipairs(D.KINDS) do tot = tot + (w[k] or 0) end
  local r = rng() * tot
  for _, k in ipairs(D.KINDS) do
    r = r - (w[k] or 0)
    if r <= 0 and (w[k] or 0) > 0 then return k end
  end
  return "imitation"
end

-- the norns' own motif from a phrase it played: its first cell
local function motif_of(ns)
  if #ns < 2 then return nil end
  local a = D.analyse({ notes = ns, L = 99 })
  local m = { notes = {} }
  local t0 = ns[a.motif[1]].t
  for _, i in ipairs(a.motif) do
    local n = ns[i]
    m.notes[#m.notes + 1] = { t = n.t - t0, d = n.d, p = n.p, v = n.v }
  end
  return m
end
D.motif_of = motif_of

-- my last motif, said again at t0 on the chords there
local function echo(motif, ctx, t0, room)
  local out = {}
  local first = motif.notes[1].p
  local ch = ctx.chord_at(t0)
  local off = H.snap(first, ch, "tone") - first
  for _, n in ipairs(motif.notes) do
    local t = t0 + n.t
    if t + 0.1 < room then
      out[#out + 1] = { t = t, d = n.d, v = (n.v or 0.7) * 0.92, gp = n.p + off, gt = t, echo = true }
    end
  end
  return out
end

-- q: the player's phrase; ctx: L, chord_at(t), rng, bold (0-1), lo, hi,
-- center, motif (my last), last_kind, quote_p (chance of a quotation),
-- quoted (answers since the last one), force (a device, for tests)
function D.answer(q, ctx)
  local a = D.analyse(q)
  local L = ctx.L
  local res = { analysis = a }
  local took = (a.n >= 3) and ctx.motif and D.similar(q, ctx.motif) >= 0.7 or false
  res.took = took
  local use_echo = ctx.motif and L >= 16 and not took and (ctx.force_echo or ctx.rng() < 0.6)
  local room = use_echo and (L - 4) or (L - 0.75)
  local notes, label, fx, kind
  local want_quote = ctx.force == "quote" or (not ctx.force and (ctx.quoted or 99) >= 3 and ctx.rng() < (ctx.quote_p or 0))
  if want_quote then
    local x
    notes, x = written(D.QUOTES, ctx, (ctx.rng() < 0.5) and 0 or 0.5, room, ctx.quote_pick)
    kind, label, fx = "quote", "quote: " .. x.name, { kind = "quote", name = x.name }
    -- after the tune, a word of the player's motif
    local qend = notes[#notes].t + notes[#notes].d
    if a.n >= 3 and qend + 2.5 < room then
      local more = DEV.sequence(a, q, ctx, room, a.motif, 1, math.ceil(qend + 0.5))
      for _, n in ipairs(more) do notes[#notes + 1] = n end
    end
  elseif a.n < 2 then
    -- nothing to answer: my own idea goes on, or a lick
    if ctx.motif then
      local mq = { notes = ctx.motif.notes, L = L }
      local ma = D.analyse(mq)
      local idx = {}
      for i = 1, #mq.notes do idx[i] = i end
      notes, label, fx = DEV.sequence(ma, mq, ctx, room, idx)
      kind, label = "own", "my idea, " .. label
      for _, n in ipairs(notes) do n.src = nil end
      use_echo = false
    else
      local x
      notes, x = written(D.LICKS, ctx, 0, room)
      kind, label, fx = "lick", "a lick of mine", { kind = "lick" }
    end
  else
    kind = ctx.force or choose(weights(a, ctx, took), ctx.rng)
    if kind == "diminish" and a.min_ioi < 0.5 then kind = "augment" end
    notes, label, fx = DEV[kind](a, q, ctx, room)
    if #notes < 2 then
      kind = "imitation"
      notes, label, fx = DEV.imitation(a, q, ctx, room)
    end
  end
  res.kind, res.label, res.fx = kind, label, fx
  -- an answer that ends early goes on with a lick of mine, or two
  if #notes > 0 and kind ~= "quote" then
    local limit = use_echo and room or (L - 0.75)
    for _ = 1, 2 do
      local e = 0
      for _, n in ipairs(notes) do e = math.max(e, n.t + math.min(n.d, 1)) end
      if e >= L * 0.35 or e + 3 >= limit then break end
      local more = written(D.LICKS, ctx, math.ceil(e + 0.75), limit)
      if #more < 3 then break end
      for _, n in ipairs(more) do notes[#notes + 1] = n end
      res.more = true
    end
  end
  if use_echo and #notes > 0 then
    local last = 0
    for _, n in ipairs(notes) do last = math.max(last, n.t + math.min(n.d, 1)) end
    local t0 = math.max(room, math.ceil((last + 0.5) * 2) / 2)
    local e = echo(ctx.motif, ctx, t0, L - 0.5)
    if #e >= 2 then
      for _, n in ipairs(e) do notes[#notes + 1] = n end
      res.label2 = "+ my motif"
      res.echo_t = t0
    end
  end
  res.shift = D.fit(notes, ctx)
  if fx and fx.axis then fx.axis = fx.axis + res.shift end
  -- the voice: the high notes and the offbeats a little louder
  local top = -1
  for _, n in ipairs(notes) do top = math.max(top, n.p) end
  for _, n in ipairs(notes) do
    local v = (n.v or 0.7) * 0.85 + 0.12
    if n.p == top then v = v + 0.08 end
    if frac(n.t) > 0.2 then v = v + 0.04 end
    n.v = util.clamp(v, 0.3, 1)
  end
  res.notes = notes
  res.motif = motif_of(notes)
  return res
end

-- a few words on what was heard (for the chart page)
function D.describe(a)
  if not a or a.n == 0 then return "nothing heard" end
  local function nn(p) return H.NAMES[p % 12 + 1] .. (p // 12 - 1) end
  return string.format("%d notes, %s, %s-%s", a.n, a.shape, nn(a.lo), nn(a.hi))
end

return D
