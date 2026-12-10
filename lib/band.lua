-- the floor under the trading: a walking bass, the ride and the hi-hat on
-- two and four (the drummer marks each new four bars), and, if asked, a
-- guitar four to the bar. Each bar is planned as a list of events, in
-- beats on a straight grid (the swing is put in when they are played).

local H = include("lib/harmony")

local B = {}

local LO, HI = 31, 50          -- where the bass walks (G1 to D3)

local function into(p, ref)
  while p < ref - 6 do p = p + 12 end
  while p > ref + 6 do p = p - 12 end
  while p < LO do p = p + 12 end
  while p > HI do p = p - 12 end
  return p
end

-- one bar of walking bass. ctx: chord_at(x) for x in beats of this bar
-- (x = 4: the next bar's first beat), prev (the last note), rng, first
-- (the form's first bar), modal
function B.bass_bar(ctx)
  local out = {}
  local prev = ctx.prev or 38
  local rng = ctx.rng
  for beat = 0, 3 do
    local ch = ctx.chord_at(beat)
    local nx = ctx.chord_at(beat + 1)
    local new_chord = (beat == 0) or (ctx.chord_at(beat - 1).root ~= ch.root) or (ctx.chord_at(beat - 1).q ~= ch.q)
    local next_new = (nx.root ~= ch.root) or (nx.q ~= ch.q) or beat == 3
    local p
    if new_chord then
      -- the root on the chord's first beat (sometimes the fifth, or the
      -- third, on a chord that lasts)
      local r = into(ch.root, prev)
      if not ctx.first and beat == 0 and not next_new and rng() < 0.12 then
        r = into(ch.root + H.Q[ch.q].tones[3], prev)
      end
      p = r
    elseif next_new then
      -- leading to the next chord's root: from a half step, from its fifth,
      -- or by a step of the scale
      local target = into(nx.root, prev)
      local r = rng()
      if r < 0.5 then
        p = target + ((prev > target) and 1 or -1)
      elseif r < 0.7 and not ctx.modal then
        p = into(nx.root + 7, target)
        if p == prev then p = target + 1 end
      else
        p = H.step(target, (prev > target) and 1 or -1, ch)
      end
      if p == prev then p = target - 1 end
    else
      -- between: a chord tone or a step of the scale, toward the target
      local target = into(nx.root, prev)
      local dir = (target > prev) and 1 or ((target < prev) and -1 or ((rng() < 0.5) and 1 or -1))
      if rng() < 0.55 then p = H.next_tone(prev, dir, ch) else p = H.step(prev, dir, ch) end
      if math.abs(p - prev) > 7 then p = H.step(prev, dir, ch) end
    end
    if p < LO then p = p + 12 end
    if p > HI then p = p - 12 end
    out[#out + 1] = { t = beat, p = p, v = (beat == 0) and 0.8 or ((beat % 2 == 1) and 0.74 or 0.7), d = 0.9 }
    prev = p
  end
  -- now and then a ghosted skip into the fourth beat, on the triplet
  if rng() < (ctx.skip or 0.1) then
    out[3].d = 0.6
    out[#out + 1] = { t = 2 + 2 / 3, p = out[3].p, v = 0.32, d = 0.25, ghost = true }
    table.sort(out, function(a, b) return a.t < b.t end)
  end
  return out, prev
end

-- one bar of drums. ctx: rng, style (1 light, 2 busy), first_of_turn,
-- last_of_turn, top (the form's first bar)
-- instruments: ride, bell, hat (the foot), kick, snare
function B.drums_bar(ctx)
  local rng = ctx.rng
  local busy = (ctx.style == 2)
  local out = {}
  local function add(t, inst, v) out[#out + 1] = { t = t, inst = inst, v = util.clamp(v, 0.05, 1.2) } end
  -- the ride: ding, ding-ga-ding
  local acc = ctx.first_of_turn and 0.18 or 0
  add(0, ctx.top and "bell" or "ride", 0.52 + acc + (rng() - 0.5) * 0.06)
  add(1, "ride", 0.6 + (rng() - 0.5) * 0.06)
  add(1.5, "ride", 0.36 + (rng() - 0.5) * 0.08)
  add(2, "ride", 0.5 + (rng() - 0.5) * 0.06)
  add(3, "ride", 0.6 + (rng() - 0.5) * 0.06)
  add(3.5, "ride", 0.36 + (rng() - 0.5) * 0.08)
  -- the foot on two and four
  add(1, "hat", 0.55)
  add(3, "hat", 0.55)
  -- the bass drum feathered, barely heard
  for b = 0, 3 do add(b, "kick", (busy and 0.26 or 0.18) + (rng() - 0.5) * 0.04) end
  -- the left hand: a comment now and then
  local n = busy and (1 + math.floor(rng() * 3)) or ((rng() < 0.35) and 1 or 0)
  local spots = { 0.5, 1.5, 2.5, 3.5, 2, 2 + 2 / 3, 1 + 2 / 3 }
  for _ = 1, n do
    add(spots[math.floor(rng() * #spots) + 1], "snare", 0.22 + rng() * 0.2)
  end
  if busy and rng() < 0.25 then add(2.5, "kick", 0.55) end
  -- the end of a four: the drummer sets up the next one
  if ctx.last_of_turn then
    if rng() < 0.5 then
      add(3, "snare", 0.42)
      add(3.5, "snare", 0.62)
    else
      add(2 + 2 / 3, "snare", 0.4)
      add(3.5, "kick", 0.5)
      add(3.5, "snare", 0.58)
    end
  end
  table.sort(out, function(a, b) return a.t < b.t end)
  return out
end

-- the guitar's chord, three strings: the root low, the seventh (or sixth),
-- the third above
function B.voicing(ch)
  local tones = H.Q[ch.q].tones
  local r = ch.root + 36
  if r < 40 then r = r + 12 end
  local third, seventh = 4, 10
  for _, x in ipairs(tones) do
    if x == 3 or x == 4 then third = x end
    if x == 9 or x == 10 or x == 11 then seventh = x end
  end
  if ch.q == "dim7" then seventh = 9 end
  return { r, r + seventh, r + 12 + third }
end

function B.guitar_bar(ctx)
  local out = {}
  for beat = 0, 3 do
    local ch = ctx.chord_at(beat)
    out[#out + 1] = { t = beat, notes = B.voicing(ch), v = (beat % 2 == 1) and 0.5 or 0.42 }
  end
  return out
end

return B
