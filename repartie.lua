-- repartie
-- trade fours with the norns
--
-- you play four bars; it answers
-- by developing your idea (the
-- same rhythm with other notes, a
-- sequence, an inversion, a
-- displacement, a quotation...),
-- then takes up what you answer
--
-- K3 start / stop the band
-- K2 the demo plays your part
-- E2 tempo  E3 form
-- E1 page: talk, chart
-- K1+E2 trade 2, 4 or 8 bars
-- K1+E3 boldness
-- K1+K2 its voice: vibes, reed
-- K1+K3 your sound
--
-- play a MIDI keyboard, the grid
-- (rows a fourth apart), or an
-- instrument on the mic (params)

engine.name = "Repartie"

local H = include("lib/harmony")
local Dv = include("lib/develop")
local Demo = include("lib/demo")
local Band = include("lib/band")
local View = include("lib/view")
local Splash = include("lib/splash")
local splash_t0 = nil      -- the opening plays until splash_t0 + Splash.DUR, or a key

local function splashing()
  return splash_t0 ~= nil and util.time() < splash_t0 + Splash.DUR
end
local function skip_splash()
  if splashing() then splash_t0 = nil; return true end
  return false
end

local g = grid.connect()
-- the grid's keys across and down: 8 x 8, 16 x 8 or 16 x 16
local function grid_size()
  local c, r = g.cols or 0, g.rows or 0
  return c > 0 and math.min(c, 16) or 16, r > 0 and math.min(r, 16) or 8
end
local m_in, m_out

local DATA = _path.data .. "repartie/"
local LOOK = 0.1           -- events are sent this long before their time

-- the voices' ranges: the norns' (vibraphone F3-F6, reed Ab2-E5) and the demo's
local RANGE = { { 53, 89, 70 }, { 44, 76, 60 } }
local DEMO_RANGE = { 55, 84, 67 }

-- ------------------------------------------------------------------------
-- state

local playing = false
local anchor_t, anchor_b, tempo = 0, 0, 120   -- the clock in beats
local count_beats = 8
local next_bar = 0
local turns = {}           -- each: { b0, L, who = "you" | "norns", notes, answered, answer, q }
local pend = {}            -- events to come, in beats (the swing already in)
local queue = {}           -- events sent to the dispatcher, in seconds
local segs = {}            -- the forms played: { b0, form, origin (its first bar) }
local form = H.FORMS[1]
local form_next = nil
local memory = { quoted = 1 }    -- motif (my last), kind (my last device), quoted (answers since a quote)
local bass_prev = 38
local start_count = 0
local page = 1
local k1 = false
local msg, msg_until = nil, 0
local held = {}            -- held[p]: keys down on that pitch (MIDI, grid)
local gheld = {}           -- the grid keys down: gheld["x,y"] = p
local open = {}            -- the notes being captured, by pitch
local lit_keys = {}        -- lit_keys[p] = { t, l }: a pitch that sounded (for the grid)
local sustain, sustained = false, {}
local shown_range = { lo = 58, hi = 76 }
local last_q, last_a = nil, nil  -- the last exchange (shown when stopped)
local hinted = {}
local player_t = -99      -- when the player last played (not the demo)

-- the ear (ref: the player's loudest, lately, as the microphone brings it)
local sync = { buf = {}, i = 0, off = nil }
local mic = { note = nil, pending = nil, alt = 0, quiet = 0, soft = 0, level = 0, ref = nil }

local function say(s, dur)
  msg = s
  msg_until = util.time() + (dur or 1.6)
end

-- a generator per seed (32-bit safe: fengari's integers are)
local function rng_new(seed)
  local M = 2147483647
  local s = math.floor(math.abs(seed) * 7919 + 104729) % M
  for _ = 1, 3 do
    s = (s * 16807) % M
    local hi, lo = math.floor(s / 46341), s % 46341
    s = (hi * lo * 7 + s) % M
    if s == 0 then s = 1 end
  end
  return function()
    s = (s * 16807) % M
    return (s - 1) / (M - 1)
  end
end
local rng = rng_new(1)
local jit = rng_new(17)

-- ------------------------------------------------------------------------
-- the clock, in beats: beat 0 is the first trade's first beat

local function beats_at(t) return anchor_b + (t - anchor_t) * tempo / 60 end
local function time_at(b) return anchor_t + (b - anchor_b) * 60 / tempo end

local function set_tempo(v)
  if playing then
    local now = util.time()
    anchor_b = beats_at(now)
    anchor_t = now
  end
  tempo = v
end

-- where the offbeat eighth falls in the beat
local SWINGS = { nil, 0.5, 0.58, 0.62, 2 / 3, 0.71 }
local function swing_s()
  local i = params:get("swing")
  -- the swing narrows as the tempo rises (Friberg and Sundstrom, 2002)
  if i == 1 then return util.clamp(0.68 - (tempo - 120) * 0.0011, 0.53, 0.68) end
  return SWINGS[i]
end

local function swing_frac(x)
  if math.abs(x - 1 / 3) < 0.01 or math.abs(x - 2 / 3) < 0.01 then return x end
  local s = swing_s()
  if x <= 0.5 then return x * 2 * s end
  return s + (x - 0.5) * 2 * (1 - s)
end
local function swung(b)
  local f = math.floor(b + 1e-6)
  return f + swing_frac(math.max(0, b - f))
end

-- ------------------------------------------------------------------------
-- the dispatcher: events wait for their moment on the script's clock

local function sched(t, f)
  local i = #queue
  while i > 0 and queue[i].t > t do i = i - 1 end
  table.insert(queue, i + 1, { t = t, f = f })
end

local function dispatcher()
  while true do
    local e = queue[1]
    if not e then
      clock.sleep(0.004)
    else
      local w = e.t - util.time()
      if w > 0.0012 then
        clock.sleep(math.min(w - 0.0008, 0.02))
      else
        table.remove(queue, 1)
        local ok, err = pcall(e.f)
        if not ok then print("repartie: " .. tostring(err)) end
      end
    end
  end
end

-- an event at beat b (swung), dt seconds off it
local function plan(b, f, dt)
  local i = #pend
  while i > 0 and pend[i].b > b do i = i - 1 end
  table.insert(pend, i + 1, { b = b, f = f, dt = dt })
end

-- ------------------------------------------------------------------------
-- the form

local function seg_at(b)
  local s = segs[1]
  for _, x in ipairs(segs) do if b >= x.b0 then s = x end end
  return s
end

local function chord_at_b(b)
  b = math.max(0, b)
  local s = seg_at(b)
  if not s then return H.chord(form, 1, 0) end
  local bar = math.floor(b / 4 + 1e-6)
  return H.chord(s.form, bar - s.origin + 1, b - bar * 4)
end

local function form_bar(b)
  local s = seg_at(math.max(0, b))
  if not s then return 1, #form.bars end
  local bar = math.floor(math.max(0, b) / 4 + 1e-6)
  return (bar - s.origin) % #s.form.bars + 1, #s.form.bars
end

-- ------------------------------------------------------------------------
-- the turns

local function trade_len() return ({ 2, 4, 8 })[params:get("trade")] * 4 end

local function turn_at(b)
  for i = #turns, 1, -1 do
    local t = turns[i]
    if b >= t.b0 and b < t.b0 + t.L then return t, i end
  end
  return nil
end

local function new_turn(b0, who)
  local t = { b0 = b0, L = trade_len(), who = who, notes = {} }
  turns[#turns + 1] = t
  while #turns > 8 do table.remove(turns, 1) end
  return t
end

local function make_next_turn(cur)
  if cur.next_made then return end
  cur.next_made = true
  local b0 = cur.b0 + cur.L
  -- a form asked for meanwhile starts with the next turn, at its top
  if form_next then
    form = H.FORMS[form_next]
    form_next = nil
    segs[#segs + 1] = { b0 = b0, form = form, origin = math.floor(b0 / 4 + 1e-6) }
  end
  new_turn(b0, (cur.who == "you") and "norns" or "you")
end

-- a note heard at beat b: whose turn it is in (the last half beat before
-- the player's turn counts as a pickup into it)
local function input_turn(b)
  local tn = turn_at(b)
  if tn and tn.who ~= "you" then
    local nx = turn_at(tn.b0 + tn.L)
    if nx and nx.who == "you" and b >= tn.b0 + tn.L - 0.5 then return nx end
    return nil
  end
  return tn
end

-- the player's phrase as the norns hears it: on a straight grid (eighths,
-- triplets; sixteenths when the swing is straight), the top note of a chord
local function phrase_of(tn, upto_b)
  local s = swing_s()
  local C = { { 0, 0 }, { 1 / 3, 1 / 3 }, { s, 0.5 }, { 1, 1 } }
  if s < 0.56 then C[#C + 1] = { 0.25, 0.25 }; C[#C + 1] = { 0.75, 0.75 } end
  local now_b = upto_b or (playing and beats_at(util.time()) or 0)
  local raw = {}
  for _, n in ipairs(tn and tn.notes or {}) do
    if n.ab < now_b then
      local f = math.floor(n.b)
      local r = n.b - f
      local best, bd = 0, 9
      for _, c in ipairs(C) do
        local dd = math.abs(r - c[1])
        if dd < bd then best, bd = c[2], dd end
      end
      local d = n.d_b or (now_b - n.ab)
      d = math.max(0.25, math.floor(d * 4 + 0.5) / 4)
      raw[#raw + 1] = { t = f + best, d = d, p = n.p, v = n.v }
    end
  end
  -- a note on a beat's third: the offbeat after it is the triplet's last
  local thirds = {}
  for _, n in ipairs(raw) do
    local r = n.t - math.floor(n.t)
    if r > 0.3 and r < 0.36 then thirds[math.floor(n.t)] = true end
  end
  for _, n in ipairs(raw) do
    local f = math.floor(n.t)
    if thirds[f] and math.abs(n.t - f - 0.5) < 0.01 then n.t = f + 2 / 3 end
  end
  table.sort(raw, function(a, b) return (a.t < b.t) or (a.t == b.t and a.p > b.p) end)
  local out = {}
  for _, n in ipairs(raw) do
    local last = out[#out]
    if last and math.abs(last.t - n.t) < 0.01 then
      last.v = math.max(last.v, n.v)
    else
      out[#out + 1] = n
    end
  end
  for i, n in ipairs(out) do
    local nx = out[i + 1]
    if nx then n.d = math.max(0.2, math.min(n.d, nx.t - n.t)) end
  end
  return { notes = out, L = tn and tn.L or 16 }
end

-- ------------------------------------------------------------------------
-- sounds

local function lit_note(p, l)
  lit_keys[p] = { t = util.time(), l = l }
end

local midi_held = {}       -- the notes sent out and not yet ended
local function midi_out_note(p, v, secs)
  if params:get("midi_out") ~= 2 or not m_out then return end
  local ch = params:get("midi_out_ch")
  local dev = m_out
  if midi_held[p] then dev:note_off(p, 0, midi_held[p].ch) end
  dev:note_on(p, util.clamp(math.floor(v * 115 + 0.5), 1, 127), ch)
  local token = { ch = ch }
  midi_held[p] = token
  sched(util.time() + math.max(0.05, secs), function()
    if midi_held[p] == token then
      dev:note_off(p, 0, ch)
      midi_held[p] = nil
    end
  end)
end

local function midi_out_all_off()
  for p, h in pairs(midi_held) do if m_out then m_out:note_off(p, 0, h.ch) end end
  midi_held = {}
end

local function play_answer(n)
  local secs = n.d * 60 / tempo
  local f = H.hz(n.p)
  if params:get("voice") == 1 then
    local ring = math.max(secs * 1.15, 0.3)
    if n.last then ring = ring + 0.9 end      -- the pedal held on the last note
    engine.vibe(f, n.v, ring, util.clamp((n.p - 70) * 0.012, -0.3, 0.3))
  else
    engine.reed(f, n.v, math.max(secs * 0.95, 0.08))
  end
  n.played = util.time()
  lit_note(n.p, 10)
  midi_out_note(n.p, n.v, secs * 0.9)
end

local function drum_now(e)
  local v = e.v * (1 + (jit() - 0.5) * 0.08)
  if e.inst == "ride" then engine.ride(v, 0)
  elseif e.inst == "bell" then engine.ride(v, 1)
  elseif e.inst == "hat" then engine.hat(v)
  elseif e.inst == "kick" then engine.kick(v)
  elseif e.inst == "snare" then engine.snare(v) end
end

-- ------------------------------------------------------------------------
-- the player's notes (MIDI, grid, mic, and the demo standing in)

local function demo_active() return params:get("demo") == 2 end

local note_on, note_off

local function take_over()
  params:set("demo", 1)
  say("you have the floor", 1.5)
  local tn = playing and turn_at(beats_at(util.time()))
  if tn and tn.who == "you" then
    local keep = {}
    for _, n in ipairs(tn.notes) do if n.src ~= "demo" then keep[#keep + 1] = n end end
    tn.notes = keep
  end
end

note_on = function(p, v, src, at)
  local now = util.time()
  if src ~= "demo" then player_t = now end
  if src ~= "demo" and playing and demo_active() then take_over() end
  if src ~= "mic" then
    held[p] = (held[p] or 0) + 1
    sustained[p] = nil
    -- the demo always sounds: with your sound off, on the rhodes
    if params:get("you_sound") < 3 or src == "demo" then engine.key_on(p, v) end
  end
  lit_note(p, 15)
  if not playing then return end
  local lat = (src == "midi" or src == "grid") and (params:get("latency") / 1000) or 0
  local ab = beats_at((at or now) - lat)
  local tn = input_turn(ab)
  if tn then
    local rec = { b = ab - tn.b0, ab = ab, p = p, v = v, src = src, on = now }
    tn.notes[#tn.notes + 1] = rec
    open[p] = rec
  end
end

note_off = function(p, src)
  if src ~= "mic" then
    held[p] = math.max(0, (held[p] or 1) - 1)
    if held[p] == 0 then
      if sustain and src ~= "demo" then sustained[p] = true else engine.key_off(p) end
    end
  end
  local rec = open[p]
  if rec then
    open[p] = nil
    if playing then rec.d_b = math.max(0.1, beats_at(util.time()) - rec.ab) end
  end
end

-- ------------------------------------------------------------------------
-- the norns answers

local function voice_range() return RANGE[params:get("voice")] end

local function answer(tn)
  tn.answered = true
  local prev
  for i, t in ipairs(turns) do if t == tn then prev = turns[i - 1] end end
  if prev and prev.who ~= "you" then prev = nil end
  local q = phrase_of(prev, tn.b0 - 0.25)
  local r = voice_range()
  local ctx = {
    L = tn.L, rng = rng, bold = params:get("bold") / 100,
    chord_at = function(t) return chord_at_b(tn.b0 + t) end,
    lo = r[1], hi = r[2], center = r[3],
    motif = memory.motif, last_kind = memory.kind, quoted = memory.quoted,
    quote_p = ({ 0, 0.14, 0.32 })[params:get("quotes")],
    force = Dv.force, force_echo = Dv.force_echo, quote_pick = Dv.quote_pick,
  }
  local t0 = util.time()
  local res = Dv.answer(q, ctx)
  tn.gen_ms = (util.time() - t0) * 1000
  -- the answer starts on the turn's first beat: a pickup it took is left out
  local keep = {}
  for _, n in ipairs(res.notes) do if n.t >= 0 then keep[#keep + 1] = n end end
  res.notes = keep
  if #keep > 0 then keep[#keep].last = true end
  memory.motif = res.motif or memory.motif
  memory.kind = res.kind
  memory.quoted = (res.kind == "quote") and 0 or (memory.quoted + 1)
  tn.answer, tn.q = res, q
  if res.took then say("you took up my idea", 2) end
  for _, n in ipairs(res.notes) do
    local f = math.floor(n.t + 1e-6) == n.t and 0.012 or 0.002
    plan(swung(tn.b0 + n.t), function() play_answer(n) end, f + (jit() - 0.5) * 0.008)
  end
end

-- the demo plays the player's turn
local function plan_demo(tn)
  tn.demo_planned = true
  if not demo_active() then return end
  local ctx = {
    L = tn.L, rng = rng, bpm = tempo,
    chord_at = function(t) return chord_at_b(tn.b0 + t) end,
    lo = DEMO_RANGE[1], hi = DEMO_RANGE[2], center = DEMO_RANGE[3],
    motif = memory.motif,
  }
  local notes, took = Demo.phrase(ctx)
  local token = {}
  tn.demo, tn.demo_took = token, took
  if not hinted.demo then
    hinted.demo = true
    plan(tn.b0, function() if demo_active() then say("demo: play to take over", 3) end end, 0)
  end
  for _, n in ipairs(notes) do
    plan(swung(tn.b0 + n.t), function()
      if not (demo_active() and tn.demo == token and playing) then return end
      local secs = math.max(0.06, n.d * 60 / tempo)
      note_on(n.p, n.v, "demo")
      sched(util.time() + secs, function() note_off(n.p, "demo") end)
    end, n.dt)
  end
end

-- ------------------------------------------------------------------------
-- the band, a bar at a time

local function plan_bar(n)
  local b0 = n * 4
  if n < 0 then
    -- the count-off: one... two... one two three four
    local slow = (count_beats == 8 and n == -2)
    for beat = 0, 3 do
      if not slow or beat % 2 == 0 then
        plan(b0 + beat, function() engine.click((beat == 0) and 0.95 or 0.75) end, 0)
      end
    end
    if n == -1 then
      plan(b0 + 1, function() engine.hat(0.5) end, 0)
      plan(b0 + 3, function() engine.hat(0.5) end, 0)
    end
    return
  end
  local chord = function(x) return chord_at_b(b0 + x) end
  local tn = turn_at(b0)
  local bar_in = tn and (math.floor((b0 - tn.b0) / 4 + 1e-6) + 1) or 1
  local bars = tn and math.floor(tn.L / 4) or 4
  local fb = form_bar(b0)
  local s = seg_at(b0)
  if params:get("bass") == 2 then
    local line
    line, bass_prev = Band.bass_bar({ chord_at = chord, prev = bass_prev, rng = rng, first = (fb == 1),
      modal = s and s.form.modal, skip = (params:get("drums") == 3) and 0.2 or 0.1 })
    for _, e in ipairs(line) do
      plan(swung(b0 + e.t), function()
        engine.bass(H.hz(e.p), e.v * (1 + (jit() - 0.5) * 0.08), math.max(0.05, e.d * 60 / tempo))
      end, -0.004 + (jit() - 0.5) * 0.004)
    end
  end
  if params:get("drums") > 1 then
    local hits = Band.drums_bar({ rng = rng, style = params:get("drums") - 1, first_of_turn = (bar_in == 1),
      last_of_turn = (bar_in == bars), top = (fb == 1) })
    for _, e in ipairs(hits) do
      plan(swung(b0 + e.t), function() drum_now(e) end, (jit() - 0.5) * 0.003)
    end
  end
  if params:get("guitar") == 2 then
    for _, e in ipairs(Band.guitar_bar({ chord_at = chord })) do
      plan(b0 + e.t, function()
        engine.guitar(H.hz(e.notes[1]), H.hz(e.notes[2]), H.hz(e.notes[3]), e.v * (1 + (jit() - 0.5) * 0.1))
      end, (jit() - 0.5) * 0.004)
    end
  end
end

-- ------------------------------------------------------------------------
-- the conductor

local function conductor()
  while true do
    if playing then
      local hb = beats_at(util.time() + LOOK)
      local cur = turns[#turns]
      if cur and hb >= cur.b0 + cur.L - 2 then make_next_turn(cur) end
      for _, tn in ipairs(turns) do
        if tn.who == "norns" and not tn.answered and hb >= tn.b0 - 0.25 then answer(tn) end
        if tn.who == "you" and not tn.demo_planned and hb >= tn.b0 - 1 then plan_demo(tn) end
      end
      while next_bar * 4 <= hb + 1 do
        plan_bar(next_bar)
        next_bar = next_bar + 1
      end
      while pend[1] and pend[1].b <= hb do
        local e = table.remove(pend, 1)
        sched(time_at(e.b) + (e.dt or 0), e.f)
      end
    end
    clock.sleep(0.01)
  end
end

local function start()
  if playing then return end
  start_count = start_count + 1
  rng = rng_new(start_count * 7 + 3)
  queue, pend = {}, {}
  tempo = params:get("tempo")
  count_beats = (params:get("countoff") == 2) and 8 or 4
  anchor_t, anchor_b = util.time() + 0.12, -count_beats
  next_bar = -count_beats // 4
  form = H.FORMS[params:get("form")]
  form_next = nil
  segs = { { b0 = 0, form = form, origin = 0 } }
  turns = {}
  open = {}
  new_turn(0, (params:get("first") == 1) and "you" or "norns")
  memory = { quoted = 1 }    -- no quotation in the first two answers
  bass_prev = 38
  -- someone has just played: they trade themselves, the demo stays quiet
  if demo_active() and util.time() - player_t < 30 then
    params:set("demo", 1)
    say("you have the floor", 2)
  end
  playing = true
end

local function stop()
  if not playing then return end
  -- what was said stays on the screen
  for i = #turns, 1, -1 do
    local t = turns[i]
    if t.answer and not last_a then last_a = t end
  end
  playing = false
  queue, pend = {}, {}
  midi_out_all_off()
  engine.keys_off()
  engine.bass_cut()
  held, open, sustained = {}, {}, {}
end

-- ------------------------------------------------------------------------
-- the ear: a monophonic instrument on the mic, as notes

local function srv_to_lua(t)
  if sync.off then return t + sync.off end
  return util.time() - 0.05
end

local function mic_on() return params:get("mic") == 2 end
-- how far a note must stand out of the room's floor (the engine follows
-- the floor): 11 dB at 0 %, 6 dB at 60 %, 3 dB at 100 %. It was a fixed
-- level, which a phone's microphone, with no gain control, did not reach
local function mic_gate() return 10 ^ ((3 + 8 * (1 - params:get("mic_sens") / 100)) / 20) end
-- the touch: the loudness against the player's own loudest notes, raised
-- so that those sound as the demo's accents do (0.12 gives 0.83), never
-- lowered: a quiet microphone is not all pianissimo, and one whose
-- loudest notes reach 0.12 is heard as it was
local function vel_of(amp)
  local k = mic.ref and util.clamp(0.12 / mic.ref, 1, 100) or 1
  return util.clamp(0.35 + 4 * amp * k, 0.3, 1)
end
-- the player's own time: before the start, or their turn (the norns'
-- answer coming back through the microphone is not the player's touch)
local function players_time(now)
  return not playing or input_turn(beats_at(now)) ~= nil
end

local function on_pv(a)
  local ts, freq, clar, amp, room = a[1], a[2] or 0, a[3] or 0, a[4] or 0, a[5] or 0
  if not ts then return end
  -- the ear's clock starts with it: the smallest lag seen over the last
  -- frames is the offset (a jump: the ear was started again)
  local o = util.time() - ts
  if sync.off and math.abs(o - sync.off) > 0.5 then sync.buf, sync.i = {}, 0 end
  sync.i = sync.i % 40 + 1
  sync.buf[sync.i] = o
  local m = math.huge
  for _, x in pairs(sync.buf) do if x < m then m = x end end
  sync.off = m
  mic.level = amp
  if not mic_on() then return end
  -- a note stands out of the room's floor; and one 30 dB under the
  -- player's loudest is over (in a very quiet room, a note's ringing tail
  -- is not held as long as it stays above the floor)
  local gate = math.max(room * mic_gate(), (mic.ref or 0) * 0.03)
  local voiced = clar > 0.6 and amp > gate and freq > 60
  local mp = voiced and (69 + 12 * math.log(freq / 440) / math.log(2)) or nil
  local now = util.time()
  -- the player's loudest follows them up at once, and down by 1 dB a
  -- second of playing
  if voiced and players_time(now) then
    mic.ref = math.max(amp, (mic.ref or amp) * 0.9962)
  end
  if mic.pending and now - mic.pending > 0.3 then mic.pending = nil end
  if mic.note then
    if not voiced then mic.quiet = mic.quiet + 1 else mic.quiet = 0 end
    if mic.quiet >= 3 then
      note_off(mic.note, "mic")
      mic.note = nil
    elseif voiced and math.abs(mp - mic.note) >= 0.75 then
      -- a new pitch, held for a few frames: a new note, slurred (it began
      -- a frame before the first one heard: the pitch follower lags)
      mic.alt = mic.alt + 1
      if mic.alt >= 3 then
        note_off(mic.note, "mic")
        mic.note = math.floor(mp + 0.5)
        note_on(mic.note, vel_of(amp), "mic", srv_to_lua(ts) - 3 / 30)
        mic.alt = 0
      end
    else
      mic.alt = 0
    end
  elseif voiced then
    if mic.pending then
      mic.note = math.floor(mp + 0.5)
      note_on(mic.note, vel_of(amp), "mic", mic.pending)
      mic.pending, mic.soft = nil, 0
    else
      -- a soft start the onset missed: voiced for a few frames
      mic.soft = mic.soft + 1
      if mic.soft >= 3 then
        mic.note = math.floor(mp + 0.5)
        note_on(mic.note, vel_of(amp), "mic", srv_to_lua(ts) - 3 / 30)
        mic.soft = 0
      end
    end
  else
    mic.soft = 0
  end
end

local function on_onset(a)
  if not (a[1] and mic_on()) then return end
  if mic.note then
    note_off(mic.note, "mic")
    mic.note = nil
  end
  mic.pending = srv_to_lua(a[1])
end

local function osc_in(path, args)
  if path == "/repartie/pv" then on_pv(args)
  elseif path == "/repartie/onset" then on_onset(args) end
end

-- ------------------------------------------------------------------------
-- MIDI in

local function midi_event(data)
  local m = midi.to_msg(data)
  local ch = params:get("midi_in_ch")
  if ch > 1 and m.ch and m.ch ~= ch - 1 then return end
  if m.type == "note_on" then
    if skip_splash() then return end
    note_on(m.note, util.clamp(m.vel / 115, 0.15, 1.15), "midi")
  elseif m.type == "note_off" then
    note_off(m.note, "midi")
  elseif m.type == "cc" and m.cc == 64 then
    sustain = (m.val >= 64)
    if not sustain then
      for p in pairs(sustained) do
        if (held[p] or 0) == 0 then engine.key_off(p) end
      end
      sustained = {}
    end
  end
end

-- ------------------------------------------------------------------------
-- the screen

local function view_notes_live(tn, now_b)
  local out = {}
  for _, n in ipairs(tn.notes) do
    out[#out + 1] = { x = n.b, d = n.d_b or math.max(0.15, now_b - n.ab), p = n.p,
      age = util.time() - n.on, demo = (n.src == "demo") }
  end
  return out
end

local function view_q_heard(q)
  local out = {}
  for _, n in ipairs(q.notes) do out[#out + 1] = { x = swung(n.t), d = n.d, p = n.p } end
  return out
end

local function view_answer(tn, q)
  local a = tn.answer
  local out = {}
  for _, n in ipairs(a.notes) do
    local src = n.src and q.notes[n.src]
    out[#out + 1] = {
      x = swung(n.t), d = n.d, p = n.p, gp = n.gp, gx = swung(n.gt or n.t),
      sx = src and swung(src.t), sp = src and src.p,
      age = n.played and (util.time() - n.played) or nil, echo = n.echo,
    }
  end
  return { notes = out, label = a.label, label2 = a.label2, kind = a.kind, fx = a.fx, L = tn.L,
    t0 = time_at(tn.b0) }
end

local function update_range(lists)
  local lo, hi = 200, -1
  for _, l in ipairs(lists) do
    for _, n in ipairs(l or {}) do lo, hi = math.min(lo, n.p), math.max(hi, n.p) end
  end
  if hi < 0 then lo, hi = 60, 74 end
  local mid = (lo + hi) / 2
  local half = math.max(8, (hi - lo) / 2 + 2)
  local tlo, thi = mid - half, mid + half
  shown_range.lo = shown_range.lo + (tlo - shown_range.lo) * 0.2
  shown_range.hi = shown_range.hi + (thi - shown_range.hi) * 0.2
end

local function roles_strip(bb)
  -- who plays each bar of the chorus being played
  local s = seg_at(bb)
  if not s then return nil end
  local n = #s.form.bars
  local bar = math.floor(bb / 4 + 1e-6)
  local fb = (bar - s.origin) % n
  local top = bar - fb
  local roles = {}
  local tn = turn_at(bb)
  for i = 1, n do
    local b = (top + i - 1) * 4
    local t = turn_at(b)
    if t then roles[i] = t.who
    elseif tn then
      -- beyond the turns known: the trading goes on
      local k = math.floor((b - tn.b0) / tn.L)
      roles[i] = (k % 2 == 0) and tn.who or ((tn.who == "you") and "norns" or "you")
    else
      roles[i] = "you"
    end
  end
  return { roles = roles, cur = fb + 1 }
end

local function chart_view(bb)
  local s = playing and seg_at(math.max(0, bb)) or { form = H.FORMS[params:get("form")], origin = 0, b0 = 0 }
  local n = #s.form.bars
  local bar = math.floor(math.max(0, bb) / 4 + 1e-6)
  local fb = (bar - s.origin) % n
  local first
  if n <= 12 then first = bar - fb
  else
    local tn = playing and turn_at(math.max(0, bb))
    first = tn and math.floor(tn.b0 / 4 + 1e-6) or bar
  end
  local st = playing and roles_strip(math.max(0, bb))
  local tb = trade_len() // 4
  local cells = {}
  for i = 0, math.min(n, 12) - 1 do
    local ab = first + i
    local fbar = (ab - s.origin) % n + 1
    local chords = s.form.bars[fbar]
    local syms = {}
    for _, c in ipairs(chords) do
      syms[#syms + 1] = H.sym({ root = (c.root + H.transpose) % 12, q = c.q })
    end
    local who
    if playing then
      local t = turn_at(ab * 4)
      who = t and t.who or (st and st.roles[fbar]) or "you"
    else
      -- before the start: the trading as it will begin
      local k = (ab // tb) % 2
      local first_who = (params:get("first") == 1) and "you" or "norns"
      who = (k == 0) and first_who or ((first_who == "you") and "norns" or "you")
    end
    cells[#cells + 1] = { syms = syms, who = who, cur = playing and (ab == bar) and bb >= 0,
      frac = playing and (math.max(0, bb) - bar * 4) / 4 or 0, fbar = fbar }
  end
  return cells
end

function redraw()
  if splashing() then
    Splash.draw(util.time() - splash_t0)
    return
  end
  local now = util.time()
  if msg and now > msg_until then msg = nil end
  local d = { page = page, playing = playing, bpm = tempo, msg = msg, now = now }
  d.form_name = H.form_name(playing and (seg_at(0) and seg_at(math.max(0, beats_at(now))).form) or H.FORMS[params:get("form")])
  d.voice = (params:get("voice") == 1) and "vibes" or "reed"
  d.bold = params:get("bold")
  d.demo = demo_active()
  if form_next and playing then d.next_form = H.FORMS[form_next].short end
  if playing then
    local b = beats_at(now)
    local bb = math.max(0, b)
    if b < 0 then
      local k = math.floor(b + count_beats)
      local nums = (count_beats == 8) and { 1, false, 2, false, 1, 2, 3, 4 } or { 1, 2, 3, 4 }
      d.count = { n = nums[k + 1] or nil, f = (b + count_beats) - k, k = k, of = count_beats }
    end
    local ch = chord_at_b(bb)
    d.chord = H.sym(ch)
    -- the next chord, and when
    for x = 0.5, 8, 0.5 do
      local c2 = chord_at_b(math.floor(bb * 2) / 2 + x)
      if c2.root ~= ch.root or c2.q ~= ch.q then d.next_chord = H.sym(c2); break end
    end
    d.bar, d.nbars = form_bar(bb)
    d.strip = roles_strip(bb)
    local tn = turn_at(bb)
    if tn and b >= 0 then
      d.turn = { who = tn.who, bar = math.floor((bb - tn.b0) / 4) + 1, beat = math.floor(bb - tn.b0) % 4 + 1,
        pos = bb - tn.b0, L = tn.L, bars = tn.L // 4, beat_f = (bb - tn.b0) % 1 }
    elseif b < 0 then
      d.turn = { who = turns[1].who, pre = true, L = turns[1].L }
    end
    -- the bubbles
    local prev, cur = nil, tn
    if tn then for i, t in ipairs(turns) do if t == tn then prev = turns[i - 1] end end end
    if tn and tn.who == "you" then
      local by_demo = demo_active()
      for _, n in ipairs(tn.notes) do if n.src ~= "demo" then by_demo = false end end
      d.q = { notes = view_notes_live(tn, b), L = tn.L, active = true, label = by_demo and "demo" or "you" }
      if prev and prev.answer then
        local va = view_answer(prev, prev.q)
        va.dim = true
        d.a = va
      end
      d.a = d.a or { notes = {}, L = tn.L, dim = true }
      d.a.typing = true
    elseif tn and tn.who == "norns" then
      if tn.answer then
        d.a = view_answer(tn, tn.q)
        d.a.active = true
        d.a.age = now - d.a.t0
        d.a.pos = bb - tn.b0
        d.q = { notes = view_q_heard(tn.q), L = tn.L, label = "you", heard = true }
        if prev and prev.notes[1] and prev.notes[1].src == "demo" then d.q.label = "demo" end
      else
        d.q = prev and { notes = view_notes_live(prev, b), L = prev.L, label = "you" } or { notes = {}, L = tn.L, label = "you" }
        d.a = { notes = {}, L = tn.L, active = true, typing = true }
      end
    else
      d.q = { notes = {}, L = turns[1] and turns[1].L or 16, label = "you" }
      d.a = { notes = {}, L = turns[1] and turns[1].L or 16 }
    end
    d.chart = chart_view(b)
    -- what was heard and said, for the chart page
    for i = #turns, 1, -1 do
      local t = turns[i]
      if t.answer then
        d.heard = Dv.describe(t.answer.analysis)
        d.said = t.answer.label .. (t.answer.label2 and (" " .. t.answer.label2) or "")
        break
      end
    end
  else
    d.idle = true
    local f = H.FORMS[params:get("form")]
    d.chord = H.sym(H.chord(f, 1, 0))
    d.nbars = #f.bars
    d.chart = chart_view(-1)
    if last_a and last_a.answer then
      d.q = { notes = view_q_heard(last_a.q), L = last_a.L, label = "you" }
      d.a = view_answer(last_a, last_a.q)
      d.heard = Dv.describe(last_a.answer.analysis)
      d.said = last_a.answer.label .. (last_a.answer.label2 and (" " .. last_a.answer.label2) or "")
    end
  end
  update_range({ d.q and d.q.notes, d.a and d.a.notes })
  d.range = shown_range
  View.draw(d, now)
end

-- ------------------------------------------------------------------------
-- the grid: a keyboard, rows a fourth apart; the chord's tones lit. Sixteen
-- rows go further both ways: they start two octaves lower

local function grid_note(x, y)
  local _, rows = grid_size()
  local low = params:get("grid_low")
  if rows > 8 then
    low = low - 24
    while low < 21 do low = low + 12 end
  end
  return low + (rows - y) * 5 + (x - 1)
end

local function grid_redraw()
  if not g then return end
  local cols, rows = grid_size()
  g:all(0)
  local now = util.time()
  if splashing() then
    -- the opening: a phrase rises on the left, its mirror answers on the right
    local t = now - splash_t0
    local Q = { 6, 4, 3, 5, 2, 3, 1 }
    -- drawn on sixteen by eight, whatever the grid's size
    local h = math.max(1, rows // 8)
    local function led(x, row, l)
      for y = (row - 1) * h + 1, row * h do g:led(math.ceil(x * cols / 16), y, l) end
    end
    for i, y in ipairs(Q) do
      local a = t - (0.3 + i * 0.09)
      if a > 0 then led(i, y, util.clamp(math.floor(13 - a * 6), 3, 13)) end
      local b = t - (1.2 + i * 0.09)
      if b > 0 then led(8 + i + 1, 9 - y, util.clamp(math.floor(13 - b * 6), 3, 13)) end
    end
    if t > 2.2 then
      local k = math.floor((t - 2.2) / 0.06) % 16 + 1
      for y = 1, 8 do led(k, y, 4) end
    end
    g:refresh()
    return
  end
  local ch = playing and chord_at_b(math.max(0, beats_at(now))) or H.chord(H.FORMS[params:get("form")], 1, 0)
  local down = {}
  for k in pairs(gheld) do
    local x, y = k:match("(%d+),(%d+)")
    down[(tonumber(y) - 1) * 16 + tonumber(x)] = true
  end
  for y = 1, rows do
    for x = 1, cols do
      local p = grid_note(x, y)
      local l = 0
      if H.is_tone(p, ch) then l = ((p - ch.root) % 12 == 0) and 5 or 3
      elseif H.in_scale(p, ch) then l = 1 end
      local lk = lit_keys[p]
      if lk and now - lk.t < 0.3 then l = math.max(l, math.floor(lk.l * (1 - (now - lk.t) / 0.3) + 0.5)) end
      if down[(y - 1) * 16 + x] then l = 15 end
      if l > 0 then g:led(x, y, util.clamp(l, 0, 15)) end
    end
  end
  g:refresh()
end

local function grid_key(x, y, z)
  if z == 1 and skip_splash() then return end
  local k = x .. "," .. y
  if z == 1 then
    local p = grid_note(x, y)
    gheld[k] = p
    note_on(p, 0.8, "grid")
  else
    local p = gheld[k]
    if p then
      gheld[k] = nil
      note_off(p, "grid")
    end
  end
end

-- ------------------------------------------------------------------------
-- keys and encoders

local SOUND_NAMES = { "rhodes", "piano", "no sound" }

function key(n, z)
  if z == 1 and n > 1 and skip_splash() then return end
  if n == 1 then
    k1 = (z == 1)
    return
  end
  if z ~= 1 then return end
  if n == 3 then
    if k1 then
      params:set("you_sound", params:get("you_sound") % 3 + 1)
      say("your sound: " .. SOUND_NAMES[params:get("you_sound")], 1.2)
    elseif playing then
      stop()
      say("K3: again", 1.5)
    else
      last_a = nil
      start()
    end
  elseif n == 2 then
    if k1 then
      params:set("voice", 3 - params:get("voice"))
      say((params:get("voice") == 1) and "it plays the vibraphone" or "it plays a breathy reed", 1.4)
    else
      params:set("demo", 3 - params:get("demo"))
      say(demo_active() and "the demo plays your part" or "your turn: play", 1.4)
    end
  end
end

function enc(n, d)
  if skip_splash() then return end
  if n == 1 then
    page = util.clamp(page + d, 1, 2)
    return
  end
  if k1 then
    if n == 2 then
      params:delta("trade", d)
      say("trading " .. ({ 2, 4, 8 })[params:get("trade")] .. " bars", 1)
    else
      params:delta("bold", d)
      say("boldness " .. params:get("bold") .. "%", 0.8)
    end
  else
    if n == 2 then params:delta("tempo", d)
    else params:delta("form", d) end
  end
end

-- ------------------------------------------------------------------------
-- parameters

local FORM_NAMES = {}
for i, f in ipairs(H.FORMS) do FORM_NAMES[i] = f.name end

local function send_mix()
  local function db(id) local v = params:get(id); return (v <= -40) and 0 or 10 ^ (v / 20) end
  -- (measured in norns-js, each part alone: the soloists about RMS 0.06
  -- while they play, the bass 0.045, the drums 0.035)
  engine.mix(0, db("answer_level") * 0.33, 0.3)
  engine.mix(1, db("you_level"), -0.3)
  engine.mix(2, db("bass_level") * 0.15, 0)
  engine.mix(3, db("drums_level") * 0.56, 0.1)
  engine.mix(4, db("guitar_level") * 0.5, -0.45)
  engine.mix(5, 0.8, 0)
end

local function send_motor()
  local m = params:get("motor")
  engine.motor(({ 4, 3.6, 6.2 })[m], (m == 1) and 0 or 0.4)
end

local function add_params()
  params:add_separator("repartie", "repartie")
  params:add_option("form", "form", FORM_NAMES, 1)
  params:set_action("form", function(v)
    if playing then
      form_next = v
      say("next: " .. H.FORMS[v].short, 1.5)
    else
      form = H.FORMS[v]
    end
  end)
  params:add_number("tempo", "tempo", 60, 260, 120)
  params:set_action("tempo", function(v) set_tempo(v) end)
  params:add_option("trade", "trade", { "2 bars", "4 bars", "8 bars" }, 2)
  params:add_option("first", "who starts", { "you", "the norns" }, 1)
  params:add_option("countoff", "count-off", { "1 bar", "2 bars" }, 2)
  params:add_option("swing", "swing", { "auto (by tempo)", "straight", "light", "medium", "triplet", "hard" }, 1)
  params:add_control("bold", "boldness", controlspec.new(0, 100, "lin", 1, 50, "%"))
  params:add_option("quotes", "quotations", { "never", "now and then", "often" }, 2)
  params:add_number("transpose", "transpose (st)", -6, 6, 0)
  params:set_action("transpose", function(v) H.transpose = v end)

  params:add_separator("repartie_norns", "the norns")
  params:add_option("voice", "its voice", { "vibraphone", "breathy reed" }, 1)
  params:add_option("motor", "vibraphone motor", { "off", "slow", "fast" }, 2)
  params:set_action("motor", function() send_motor() end)
  params:add_control("answer_level", "its level (dB)", controlspec.new(-40, 6, "lin", 0.5, 0, "dB"))
  params:set_action("answer_level", function() send_mix() end)
  params:add_control("answer_send", "its reverb", controlspec.new(0, 1, "lin", 0.01, 0.3))
  params:set_action("answer_send", function(v) engine.send(0, v) end)

  params:add_separator("repartie_you", "you")
  params:add_option("demo", "demo soloist", { "off", "on" }, 2)
  params:add_option("you_sound", "your sound", { "rhodes", "piano", "none" }, 1)
  params:set_action("you_sound", function(v) engine.you_sound((v == 2) and 1 or 0) end)
  params:add_control("you_level", "your level (dB)", controlspec.new(-40, 6, "lin", 0.5, 0, "dB"))
  params:set_action("you_level", function() send_mix() end)
  params:add_number("midi_in", "midi in", 1, 16, 1)
  params:set_action("midi_in", function(v)
    if m_in then m_in.event = nil end
    m_in = midi.connect(v)
    m_in.event = midi_event
  end)
  params:add_option("midi_in_ch", "midi channel", { "all", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16" }, 1)
  params:add_number("grid_low", "grid's lowest note", 24, 60, 48)
  params:add_option("mic", "an instrument on the mic", { "off", "on" }, 1)
  params:set_action("mic", function(v)
    -- a new start: the player's level learnt again
    mic.ref = nil
    engine.mic(v - 1)
  end)
  params:add_control("micgain", "mic gain", controlspec.new(0.25, 8, "exp", 0, 1, "x"))
  params:set_action("micgain", function(v) engine.micgain(v) end)
  params:add_control("mic_sens", "mic sensitivity", controlspec.new(0, 100, "lin", 1, 60, "%"))
  params:set_action("mic_sens", function(v)
    engine.gate(mic_gate())
    -- (60 %: 0.13, measured: a soft phrase all heard, a tremolo not cut)
    engine.thresh(0.3 - 0.28 * v / 100)
  end)
  params:add_number("latency", "your latency (ms)", -50, 200, 0)

  params:add_separator("repartie_band", "the band")
  params:add_option("bass", "bass", { "off", "walking" }, 2)
  params:set_action("bass", function(v) if v == 1 then engine.bass_cut() end end)
  params:add_option("drums", "drums", { "off", "light", "busy" }, 2)
  params:add_option("guitar", "guitar", { "off", "four to the bar" }, 1)
  params:add_control("bass_level", "bass level (dB)", controlspec.new(-40, 6, "lin", 0.5, 0, "dB"))
  params:set_action("bass_level", function() send_mix() end)
  params:add_control("drums_level", "drums level (dB)", controlspec.new(-40, 6, "lin", 0.5, 0, "dB"))
  params:set_action("drums_level", function() send_mix() end)
  params:add_control("guitar_level", "guitar level (dB)", controlspec.new(-40, 6, "lin", 0.5, 0, "dB"))
  params:set_action("guitar_level", function() send_mix() end)

  params:add_separator("repartie_fx", "effects")
  params:add_control("space", "reverb", controlspec.new(0, 1, "lin", 0.01, 0.35))
  params:set_action("space", function(v) engine.space(v) end)
  params:add_control("reverb_size", "reverb size", controlspec.new(0, 100, "lin", 1, 60, "%"))
  params:set_action("reverb_size", function(v) engine.fx("room", 0.05 + 0.9 * v / 100) end)
  params:add_control("comp", "compression", controlspec.new(0, 100, "lin", 1, 30, "%"))
  params:set_action("comp", function(v) engine.fx("comp", v / 100) end)
  params:add_control("bass_eq", "bass", controlspec.new(-12, 12, "lin", 0.5, 0, "dB"))
  params:set_action("bass_eq", function(v) engine.fx("bass", v) end)
  params:add_control("treble", "treble", controlspec.new(-12, 12, "lin", 0.5, 0, "dB"))
  params:set_action("treble", function(v) engine.fx("treble", v) end)
  params:add_control("level", "level", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:set_action("level", function(v) engine.level(v) end)

  params:add_separator("repartie_midi", "midi out")
  params:add_option("midi_out", "midi out", { "off", "the norns' answers" }, 1)
  params:add_number("midi_out_dev", "out device", 1, 16, 1)
  params:set_action("midi_out_dev", function(v) m_out = midi.connect(v) end)
  params:add_number("midi_out_ch", "out channel", 1, 16, 1)
end

-- ------------------------------------------------------------------------

function init()
  splash_t0 = util.time()
  add_params()
  if util.file_exists(DATA .. "params.pset") then params:read(DATA .. "params.pset") end
  -- each time: the demo ready to play your part, the mic not listening
  params:set("demo", 2)
  params:set("mic", 1)
  params:bang()
  form = H.FORMS[params:get("form")]
  g.key = grid_key
  osc.event = osc_in
  clock.run(conductor)
  clock.run(dispatcher)
  clock.run(function()
    while true do
      clock.sleep(1 / 30)
      local ok, err = pcall(function()
        redraw()
        grid_redraw()
      end)
      if not ok then print("repartie: " .. tostring(err)) end
    end
  end)
end

function cleanup()
  util.make_dir(DATA)
  params:write(DATA .. "params.pset")
  osc.event = nil
  if m_in then m_in.event = nil end
end
