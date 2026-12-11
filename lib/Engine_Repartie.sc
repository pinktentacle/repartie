// Engine_Repartie -- trading fours: a rhythm section (a ride cymbal, the
// hi-hat's foot, a feathered bass drum, a snare, a walking upright bass, a
// guitar if asked), the player's Rhodes or piano, the norns' vibraphone or
// breathy reed, and an ear for a monophonic instrument on the microphone.
//
// THE NORNS' VOICES.
//   vibraphone  an aluminium bar struck by a yarn mallet: its first three
//               modes, tuned 1 : 4 : 10 as on a vibraphone, the higher
//               ones dying sooner and louder when struck harder; the
//               resonator tube sings the fundamental, and the motor's
//               discs turning in the tubes make the vibraphone's vibrato,
//               which is in the amplitude. One motor for every bar: each
//               note starts at the motor's phase. The damper falls after
//               the note.
//   reed        a breathy reed, one note at a time: a sawtooth and a pulse
//               through a filter that opens with the breath (a reed closes
//               more as the pressure rises), the bore's formants, the air
//               in the mouthpiece pulsed by the reed, a scoop up into
//               tongued notes, a late vibrato.
// THE PLAYER'S SOUND.
//   Rhodes      a tine: a sine phase-modulated by itself (the bark, more
//               when struck hard, fading), the tine's second mode (6.27
//               times higher, a cantilever's) for the ping, the pickup's
//               asymmetry (even harmonics).
//   piano       a stiff string's eight partials, each a little sharp,
//               struck by a felt hammer that hardens with velocity, and a
//               second string a hair sharp: they beat, and the sound has a
//               prompt decay and an aftersound.
// THE BAND.
//   bass        an upright plucked by a finger: eight stiff partials, the
//               box's air and top, the finger's thump; one note at a time
//   ride        one cymbal, struck again and again: sixteen inharmonic
//               modes, its cup, the stick's ping, and the wash, which grows
//               as the strokes come
//   hat, kick, snare, click (the count), guitar (Karplus-Strong strings,
//   strummed and muted, four to the bar)
// THE EAR.
//   it takes its level from the room: the room's floor is followed, what
//   the detectors hear is lifted until that floor is at -48 dBFS (by 30
//   dB at most), and a note must stand out of the floor by the gate, not
//   reach a fixed level: a phone's microphone, with no gain control of
//   its own, brings an instrument far quieter than a studio's.
//
//   vibe(freq, vel, dur, pan)   reed(freq, vel, dur)
//   key_on(note, vel), key_off(note), keys_off()   you_sound(k) 0 Rhodes 1 piano 2 none
//   bass(freq, vel, dur), bass_cut()
//   ride(vel, bell), hat(vel), kick(vel), snare(vel), click(vel)
//   guitar(f1, f2, f3, vel)
//   motor(rate, depth)          the vibraphone's motor
//   mix(part, gain, pan), send(part, x)
//                               parts: 0 the norns 1 you 2 bass 3 drums 4 guitar 5 the count
//   mic(on), micgain(x), gate(x), thresh(x)   the ear; gate: how far a
//                               note must stand out of the room's floor, a
//                               ratio (2 is 6 dB)
//   fx(name, x), space(x), level(x)
//
//   to the script (OSC, port 10111), while the ear listens:
//   /repartie/pv t freq clarity amp floor     30 times a second; amp and
//                               floor (the room's) as they come, not lifted
//   /repartie/onset t amp

Engine_Repartie : CroneEngine {
	var grpE, grpS, master, ride, ear, bus, sendBus, lua, osc,
		keys, order, bassNode, bassUntil = 0, reedNode, reedFree = 0, reedLeg = 0, youSound = 0,
		gains, pans, sends, motorRate = 4.0, motorDepth = 0.35, micGain = 1, gate = 2, thresh = 0.13;

	*new { arg context, doneCallback;
		^super.new(context, doneCallback);
	}

	*defs {
		var out = { arg sig;
			sig = Pan2.ar(sig * \amp.ir(1), \pan.ir(0).clip(-1, 1));
			Out.ar(\out.ir(0), sig);
			Out.ar(\fx.ir(0), sig * \send.ir(0));
		};
		var bessel = [1.0, 1.594, 2.136, 2.296, 2.653, 2.918, 3.156, 3.501];
		^[
			// --------------------------------------------------- the norns' voices
			SynthDef(\repartie_vibe, {
				var f = \freq.ir(440), v = \vel.ir(0.7), dur = \dur.ir(0.6);
				var hard = v.linlin(0.2, 1.1, 0.15, 1).clip(0.1, 1);
				var cut = (1500 + (5500 * hard * hard)).min(15000);
				var exc = LPF.ar(LPF.ar(Impulse.ar(0), cut), cut);
				var t1 = (5.5 * ((220 / f) ** 0.45)).clip(1.4, 7);
				var modes = Ringz.ar(exc, (f * [1, 3.984, 9.92]).min(18000), t1 * [1, 0.24, 0.08],
					[1, 0.3 * hard, 0.1 * hard * hard]);
				var wob = 1 - (\mdepth.ir(0.35) * 0.5 * (1 - SinOsc.kr(\mrate.ir(4), \mphase.ir(0))));
				var tock = BPF.ar(WhiteNoise.ar, 2800, 1.2) * EnvGen.ar(Env.perc(0.0003, 0.005)) * 0.12 * hard;
				var damp = EnvGen.ar(Env([1, 1, 0], [dur, 0.16], [0, -3]), doneAction: 2);
				out.(((modes[0] * wob) + modes[1] + modes[2] + tock) * damp * v * 0.32);
			}),
			SynthDef(\repartie_reed, {
				var f = \freq.ir(220), v = \vel.ir(0.7), dur = \dur.ir(0.5), leg = \legato.ir(0);
				var att = 0.045 - (0.032 * leg);
				var press = EnvGen.ar(Env([0, 1, 0.84, 0.76, 0], [att, 0.09, dur.max(0.04), 0.12], [2, -2, -1, -3]), doneAction: 2)
					* EnvGen.kr(Env.asr(0, 1, 0.05), \gate.kr(1), doneAction: 2);
				var scoop = EnvGen.kr(Env([(-0.5 * (1 - leg)) - 0.06, 0], [0.08], [-4]));
				var vib = SinOsc.kr(Rand(4.6, 5.3), 0, EnvGen.kr(Env([0, 0, 0.2], [0.28, 0.45], [0, 2])));
				var freq = f * (scoop + vib + LFNoise1.kr(2.3, 0.04)).midiratio;
				var p = press * v.linlin(0.2, 1.1, 0.4, 1).clip(0.3, 1);
				var src = Saw.ar(freq) + (Pulse.ar(freq, 0.4) * 0.5);
				var tone = RLPF.ar(src, ((freq * 1.6) + 250 + (p * p * 3600)).clip(200, 9000), 0.7);
				var body = (BPF.ar(tone, 520, 1.0) * 1.5) + (BPF.ar(tone, 1400, 1.2) * 0.8) + (tone * 0.22);
				var puff = (LFTri.ar(freq) * 0.5) + 0.5;
				var hiss = BPF.ar(WhiteNoise.ar, (1700 + (f * 2)).min(6000), 1.1) * (0.4 + (0.6 * puff)) * 0.55 * (1.25 - (0.5 * p));
				out.(LPF.ar((body * 0.3) + (hiss * 0.32), 7500) * p);
			}),

			// --------------------------------------------------- the player's sound
			SynthDef(\repartie_rhodes, {
				var f = \freq.ir(262), v = \vel.ir(0.7);
				var dec = (4.5 * ((262 / f) ** 0.55)).clip(1, 9);
				var amp = EnvGen.ar(Env([0, 1, 0.62, 0.0001], [0.0015, 0.14, dec], [0, -2, -3]));
				var idx = (0.15 + (2.2 * v * v)) * EnvGen.kr(Env([1, 0.2], [0.45], -4));
				var tine = SinOsc.ar(f, SinOsc.ar(f) * idx);
				var ping = SinOsc.ar((f * 6.27).min(16000)) * EnvGen.ar(Env.perc(0.0005, (0.05 * (262 / f).min(2)).max(0.02))) * 0.22 * v;
				var x = (tine * amp) + ping;
				var pick = LeakDC.ar(x + (x.squared * (0.2 + (0.35 * v))));
				var rel = EnvGen.kr(Env.asr(0.001, 1, 0.16), \gate.kr(1), doneAction: 2);
				Line.kr(0, 0, dec + 0.3, doneAction: 2);
				out.(pick * rel * v.linlin(0.1, 1.1, 0.3, 1).clip(0.2, 1) * 0.24);
			}),
			SynthDef(\repartie_piano, {
				var f = \freq.ir(262), v = \vel.ir(0.7);
				var cut = (700 + f + (7000 * v * v)).min(16000);
				var exc = LPF.ar(LPF.ar(Impulse.ar(0), cut), cut);
				var ratios = [1, 2.0016, 3.0054, 4.0128, 5.025, 6.043, 7.068, 8.1];
				var amps = [1, 0.7, 0.45, 0.32, 0.22, 0.12, 0.05, 0.06];
				var t = (7 * ((220 / f) ** 0.6)).clip(1.2, 14);
				var decs = [1, 0.7, 0.55, 0.42, 0.34, 0.28, 0.24, 0.2];
				var s1 = Klank.ar(`[ratios, amps, decs], exc, f, 0, t);
				var s2 = Klank.ar(`[ratios, amps, decs * 0.55], exc, f * 1.0011, 0, t);
				var thump = LPF.ar(WhiteNoise.ar, 250) * EnvGen.ar(Env.perc(0.001, 0.025)) * 0.3 * v;
				var rel = EnvGen.kr(Env.asr(0, 1, (0.08 + (25 / f)).min(0.35)), \gate.kr(1), doneAction: 2);
				Line.kr(0, 0, t + 0.4, doneAction: 2);
				out.((((s1 + s2) * 0.5) + thump) * rel * v.linlin(0.1, 1.1, 0.3, 1).clip(0.2, 1) * 0.2);
			}),

			// ------------------------------------------------------------- the band
			SynthDef(\repartie_bass, {
				var f = \freq.ir(55), v = \vel.ir(0.8), dur = \dur.ir(0.4);
				var exc = LPF.ar(Impulse.ar(0), 480 + (1500 * v));
				var parts = Array.fill(8, { arg i;
					var n = i + 1;
					var fn = f * n * (1 + (0.0001 * n * n)).sqrt;
					var a = (((n * pi * 0.28).sin.abs) + 0.05) / (n ** 1.1);
					Ringz.ar(exc, fn.min(12000), (2.4 * ((55 / f) ** 0.3)) / (1 + (0.45 * i)), a)
				});
				var str = Mix(parts);
				var body = (BPF.ar(str, 105, 0.6) * 0.9) + (BPF.ar(str, 245, 0.8) * 0.3);
				var thump = LPF.ar(WhiteNoise.ar, 220) * EnvGen.ar(Env.perc(0.002, 0.03)) * 0.45 * v;
				var env = EnvGen.ar(Env([0, 1, 1, 0], [0.002, dur, 0.07], [0, 0, -3]), doneAction: 2)
					* EnvGen.kr(Env.asr(0, 1, 0.03), \gate.kr(1), doneAction: 2);
				var sig = ((str * 0.7) + body + thump) * env * (v ** 0.8);
				out.((sig * 1.2).tanh * 0.5);
			}),
			// one ride, re-struck: a new stroke adds to what still rings
			SynthDef(\repartie_ride, {
				var trig = \t_hit.tr(0);
				var v = Latch.kr(\vel.kr(0.5), trig), bell = Latch.kr(\bell.kr(0), trig);
				var imp = LPF.ar(T2A.ar(trig), 9000) * v;
				var fr = [361, 512, 723, 891, 1102, 1340, 1611, 1922, 2263, 2650, 3087, 3561, 4083, 4684, 5355, 6073];
				var bow = Klank.ar(`[fr, Array.fill(16, { arg k; 1 / (1 + (0.15 * k)) }), Array.fill(16, { arg k; 3.2 - (0.14 * k) })],
					imp * (1 - bell));
				var cup = Klank.ar(`[[688, 1152, 1617, 2296, 3021, 4113], [1, 0.8, 0.55, 0.4, 0.28, 0.18], [2.2, 1.9, 1.5, 1.1, 0.8, 0.6]],
					imp * bell);
				var ping = Mix(Ringz.ar(imp, [3420, 5150], [0.3, 0.2], 0.5));
				var wash = BPF.ar(HPF.ar(WhiteNoise.ar, 4500), 8000, 1.2) * Decay2.kr(trig * v, 0.01, 1.2);
				var sig = (bow * 0.035) + (cup * 0.07) + (ping * 0.1) + (wash * 0.05);
				sig = Pan2.ar(sig * \amp.kr(1), \pan.kr(0));
				Out.ar(\out.ir(0), sig);
				Out.ar(\fx.ir(0), sig * \send.kr(0));
			}),
			// the hi-hat closed by the foot: the metal, and the two cymbals' clap
			SynthDef(\repartie_hat, {
				var v = \vel.ir(0.5);
				var sq = Mix(LFPulse.ar([205.35, 304.41, 369.64, 522.71, 540.54, 812.21] * 1.45, 0, 0.5)) - 3;
				var metal = HPF.ar(BPF.ar(sq, 8800, 0.7) + (BPF.ar(sq, 6200, 0.9) * 0.4), 5000);
				var env = EnvGen.ar(Env([0, 1, 0.25, 0], [0.002, 0.012, 0.05], -4), doneAction: 2);
				var chick = BPF.ar(WhiteNoise.ar, 900, 1.5) * EnvGen.ar(Env.perc(0.001, 0.014)) * 0.35;
				out.(((metal * env * 0.35) + chick) * v);
			}),
			// the bass drum, feathered: the head's fundamental bent by the felt beater
			SynthDef(\repartie_kick, {
				var v = \vel.ir(0.3), f0 = 56;
				var bend = EnvGen.kr(Env([1.35, 1], [0.04], -5));
				var body = SinOsc.ar(f0 * bend, 0.5pi) * EnvGen.ar(Env.perc(0.003, 0.42, 1, -5));
				var m2 = SinOsc.ar(f0 * 1.594 * bend) * EnvGen.ar(Env.perc(0.002, 0.1)) * 0.25;
				var felt = LPF.ar(WhiteNoise.ar, 600) * EnvGen.ar(Env.perc(0.001, 0.02)) * 0.3;
				Line.kr(0, 0, 0.55, doneAction: 2);
				out.((body + m2 + felt) * v * 0.7);
			}),
			// a jazz snare, tuned high: the head's modes, the shell, the wires
			// buzzing as long as the head moves, the stick
			SynthDef(\repartie_snare, {
				var v = \vel.ir(0.4), f0 = 215;
				var exc = LPF.ar(Impulse.ar(0), 2500 + (6000 * v));
				var head = Mix(Ringz.ar(exc, f0 * bessel, [0.18, 0.12, 0.09, 0.08, 0.06, 0.05, 0.045, 0.04],
					[1, 0.8, 0.6, 0.5, 0.45, 0.4, 0.3, 0.25]));
				var shell = Mix(Ringz.ar(exc, [460, 900], 0.05, [0.3, 0.15]));
				var wires = BPF.ar(HPF.ar(WhiteNoise.ar, 1800), 5000, 1.6)
					* (Amplitude.ar(head, 0.001, 0.06) + EnvGen.ar(Env.perc(0.001, 0.12 + (0.05 * v), 1, -4)));
				var stick = HPF.ar(WhiteNoise.ar, 2500) * EnvGen.ar(Env.perc(0.0003, 0.004)) * 0.4;
				var sig = (((head * 0.5) + shell) * (v ** 1.4)) + (wires * 0.7 * (v ** 0.9)) + (stick * v);
				Line.kr(0, 0, 0.5, doneAction: 2);
				out.((sig * 1.2).tanh * 0.55);
			}),
			// the drummer's sticks, counting off
			SynthDef(\repartie_click, {
				var exc = LPF.ar(Impulse.ar(0), 10000);
				var sig = Mix(Ringz.ar(exc, [2250, 3420, 5100], [0.03, 0.02, 0.012], [1, 0.6, 0.3]));
				Line.kr(0, 0, 0.15, doneAction: 2);
				out.(sig * \vel.ir(0.8) * 0.3);
			}),
			// three strings strummed down and muted at once: four to the bar
			SynthDef(\repartie_guitar, {
				var v = \vel.ir(0.5);
				var fs = [\f1.ir(110), \f2.ir(196), \f3.ir(247)];
				var strings = Mix(fs.collect({ arg f, i;
					var trig = DelayN.ar(Impulse.ar(0), 0.03, i * 0.008);
					Pluck.ar(WhiteNoise.ar * 0.6, trig, 0.05, 1 / f.max(25), 1.5, 0.4)
				}));
				var env = EnvGen.ar(Env([0, 1, 0.7, 0], [0.003, 0.14, 0.07], [0, -2, -4]), doneAction: 2);
				var body = (BPF.ar(strings, 220, 1.0) * 0.8) + LPF.ar(strings, 2600);
				out.(body * env * v * 0.3);
			}),

			// -------------------------------------------------------------- the ear
			// a monophonic instrument: its pitch (and how clear it is), its
			// loudness, and where its notes begin.
			// THE EAR HEARS A QUIET ROOM. The room's floor is the level's low,
			// in dB: it falls to the level at once and rises 2 dB a second, so
			// that a held note or a long phrase does not carry it up (in the
			// first second it rises fast, to find the room). What the pitch
			// follower and the onset detector hear is lifted until that floor
			// is at -48 dBFS, by 30 dB at most: the pitch follower's threshold
			// and the onset detector's whitening floor are fixed levels, which
			// a phone's microphone did not reach. A note must then stand out of
			// the floor by the gate (2 is 6 dB) instead of reaching a fixed
			// level: lifted, the room's own noise would otherwise be heard as
			// notes. The floor is never taken under -80 dBFS (a microphone
			// with its noise suppressed is all but silent between notes).
			SynthDef(\repartie_ear, {
				var raw = HPF.ar(SoundIn.ar(0) * \micgain.kr(1).lag(0.1), 70);
				// (Amplitude.kr on an audio input runs its times 64 times too fast)
				var amp = A2K.kr(Amplitude.ar(raw, 0.004, 0.08));
				var quiet = Slew.kr(amp.max(1e-4).ampdb, EnvGen.kr(Env([80, 80, 2], [1.2, 0.5])), 400).dbamp;
				var lift = (0.004 / quiet).clip(1, 31.6).lag(0.5);
				var in = raw * lift;
				// (32 bins an octave: with 16 the search can stop a semitone off on
				// low notes with strong second harmonics. Its threshold is on the
				// lifted signal: a little above the floor)
				var pitch = Pitch.kr(in, 220, 80, 1400, 100, 32, 5, 0.006, 0.5, 1, 1);
				var chain = FFT(LocalBuf(512), in, 0.5, 1);
				// (with the Hann window the detection function runs low: 0.4 never
				// fired; and a level that only wavers, a tremolo, is not a new
				// note: the level must have risen by half again in 50 ms, counted
				// from a little above the floor, so that the room's noise wavering
				// is not a rise either)
				var rise = amp / (DelayN.kr(amp, 0.05, 0.05) + (quiet * 0.3));
				var onset = Onsets.kr(chain, \thresh.kr(0.13), \rcomplex, 0.8, 0.05, 8, 11)
					* (amp > (quiet * \gate.kr(2) * 0.7)) * (rise > 1.6);
				var now = Sweep.kr(0, 1);
				SendReply.kr(onset, '/repartie/onset', [now, amp]);
				SendReply.kr(Impulse.kr(30), '/repartie/pv', [now, pitch[0], pitch[1], amp, quiet]);
			}),

			// ----------------------------------------------------------- the master
			SynthDef(\repartie_master, {
				var sig = In.ar(\in.kr(0), 2);
				var snd = In.ar(\sendIn.kr(0), 2);
				var comp = \comp.kr(0.3).lag(0.1).clip(0, 1);
				var thresh, slope, makeup;
				var verb = FreeVerb2.ar(snd[0], snd[1], 1, \room.kr(0.6).clip(0, 1), \damp.kr(0.5).clip(0, 1));
				sig = BLowShelf.ar(sig, 120, 1, \bass.kr(0).lag(0.1).clip(-15, 15));
				sig = BHiShelf.ar(sig, 5000, 1, \treble.kr(0).lag(0.1).clip(-15, 15));
				thresh = (-30 * comp).dbamp;
				slope = 1 / (1 + (5 * comp));
				makeup = thresh.pow((slope - 1) * 0.6);
				sig = Compander.ar(sig, sig[0].abs.max(sig[1].abs), thresh, 1, slope, 0.01, 0.15) * makeup;
				sig = sig + (verb * \space.kr(0.35).lag(0.1));
				// the trim: to be set from a measure in the browser
				sig = Limiter.ar(LeakDC.ar(sig) * \level.kr(1).lag(0.1) * 1.0, 0.95, 0.01);
				Out.ar(\out.kr(0), sig);
			})
		]
	}

	partArgs { arg p, pan;
		^[\out, bus, \fx, sendBus, \amp, gains[p], \pan, (pan ? pans[p]).clip(-1, 1), \send, sends[p]]
	}

	alloc {
		var s = context.server;
		Engine_Repartie.defs.do(_.add);
		s.sync;
		bus = Bus.audio(s, 2);
		sendBus = Bus.audio(s, 2);
		grpE = Group.head(context.xg);
		grpS = Group.after(grpE);
		master = Synth.tail(context.xg, \repartie_master, [\in, bus, \sendIn, sendBus, \out, context.out_b]);
		gains = [1, 0.9, 0.85, 0.7, 0.5, 0.8];
		pans = [0.3, -0.3, 0, 0.1, -0.45, 0];
		sends = [0.3, 0.16, 0.05, 0.1, 0.1, 0];
		ride = Synth.head(grpS, \repartie_ride, [\out, bus, \fx, sendBus, \amp, gains[3], \pan, 0.2, \send, sends[3]]);
		keys = Dictionary.new;
		order = List.new;
		lua = NetAddr("127.0.0.1", 10111);
		osc = [
			OSCFunc({ arg msg; lua.sendMsg('/repartie/pv', *msg[3..]) }, '/repartie/pv'),
			OSCFunc({ arg msg; lua.sendMsg('/repartie/onset', *msg[3..]) }, '/repartie/onset')
		];

		this.addCommand("vibe", "ffff", { arg msg;
			var f = msg[1].clip(40, 5000), v = msg[2].clip(0, 1.3), d = msg[3].clip(0.05, 6);
			Synth.tail(grpS, \repartie_vibe, this.partArgs(0, pans[0] + msg[4].clip(-1, 1)) ++ [\freq, f, \vel, v, \dur, d,
				\mrate, motorRate, \mdepth, motorDepth, \mphase, (SystemClock.seconds * motorRate).frac * 2pi]);
		});
		this.addCommand("reed", "fff", { arg msg;
			var f = msg[1].clip(40, 3000), v = msg[2].clip(0, 1.3), d = msg[3].clip(0.05, 6);
			var now = SystemClock.seconds, leg = 0;
			if (reedNode.notNil and: { now < reedFree }) {
				reedNode.set(\gate, 0);
				if (now < reedLeg) { leg = 1 };
			};
			reedNode = Synth.tail(grpS, \repartie_reed, this.partArgs(0) ++ [\freq, f, \vel, v, \dur, d, \legato, leg]);
			reedFree = now + d + 0.25;
			reedLeg = now + d + 0.04;
		});

		this.addCommand("key_on", "if", { arg msg;
			var n = msg[1].asInteger.clip(0, 127), v = msg[2].clip(0, 1.3), now = SystemClock.seconds;
			var f = n.midicps, life, node, old;
			old = keys[n];
			if (old.notNil) {
				if (now < old[1]) { old[0].set(\gate, 0) };
				keys.removeAt(n);
				order.remove(n);
			};
			if (youSound < 2) {
				// no more than twelve at once: the oldest let go
				if (order.size >= 12) {
					var o = order.removeAt(0), k = keys[o];
					if (k.notNil) { if (now < k[1]) { k[0].set(\gate, 0) }; keys.removeAt(o) };
				};
				life = (youSound == 0).if({ (4.5 * ((262 / f) ** 0.55)).clip(1, 9) + 0.25 }, { (7 * ((220 / f) ** 0.6)).clip(1.2, 14) + 0.35 });
				node = Synth.tail(grpS, [\repartie_rhodes, \repartie_piano][youSound],
					this.partArgs(1, pans[1] + ((n - 64) * 0.008)) ++ [\freq, f, \vel, v]);
				keys[n] = [node, now + life];
				order.add(n);
			};
		});
		this.addCommand("key_off", "i", { arg msg;
			var n = msg[1].asInteger, old = keys[n];
			if (old.notNil) {
				if (SystemClock.seconds < old[1]) { old[0].set(\gate, 0) };
				keys.removeAt(n);
				order.remove(n);
			};
		});
		this.addCommand("keys_off", "", { arg msg;
			var now = SystemClock.seconds;
			keys.do({ arg k; if (now < k[1]) { k[0].set(\gate, 0) } });
			keys = Dictionary.new;
			order = List.new;
		});
		this.addCommand("you_sound", "i", { arg msg; youSound = msg[1].asInteger.clip(0, 2) });

		this.addCommand("bass", "fff", { arg msg;
			var f = msg[1].clip(20, 400), v = msg[2].clip(0, 1.3), d = msg[3].clip(0.05, 4), now = SystemClock.seconds;
			if (bassNode.notNil and: { now < bassUntil }) { bassNode.set(\gate, 0) };
			bassNode = Synth.tail(grpS, \repartie_bass, this.partArgs(2) ++ [\freq, f, \vel, v, \dur, d]);
			bassUntil = now + d + 0.06;
		});
		this.addCommand("bass_cut", "", { arg msg;
			if (bassNode.notNil and: { SystemClock.seconds < bassUntil }) { bassNode.set(\gate, 0) };
			bassNode = nil;
		});

		this.addCommand("ride", "ff", { arg msg;
			ride.set(\vel, msg[1].clip(0, 1.3), \bell, msg[2].clip(0, 1), \t_hit, 1);
		});
		this.addCommand("hat", "f", { arg msg;
			Synth.tail(grpS, \repartie_hat, this.partArgs(3, pans[3] - 0.25) ++ [\vel, msg[1].clip(0, 1.3)]);
		});
		this.addCommand("kick", "f", { arg msg;
			Synth.tail(grpS, \repartie_kick, this.partArgs(3, 0) ++ [\vel, msg[1].clip(0, 1.3)]);
		});
		this.addCommand("snare", "f", { arg msg;
			Synth.tail(grpS, \repartie_snare, this.partArgs(3, pans[3] - 0.1) ++ [\vel, msg[1].clip(0, 1.3)]);
		});
		this.addCommand("click", "f", { arg msg;
			Synth.tail(grpS, \repartie_click, this.partArgs(5) ++ [\vel, msg[1].clip(0, 1.3)]);
		});
		this.addCommand("guitar", "ffff", { arg msg;
			Synth.tail(grpS, \repartie_guitar, this.partArgs(4) ++ [\f1, msg[1].clip(30, 2000), \f2, msg[2].clip(30, 2000),
				\f3, msg[3].clip(30, 2000), \vel, msg[4].clip(0, 1.3)]);
		});

		this.addCommand("motor", "ff", { arg msg;
			motorRate = msg[1].clip(0.1, 12);
			motorDepth = msg[2].clip(0, 1);
		});
		this.addCommand("mix", "iff", { arg msg;
			var p = msg[1].asInteger;
			if (p >= 0 and: { p < 6 }) {
				gains[p] = msg[2].clip(0, 4);
				pans[p] = msg[3].clip(-1, 1);
				if (p == 3) { ride.set(\amp, gains[3], \pan, (pans[3] + 0.1).clip(-1, 1)) };
			};
		});
		this.addCommand("send", "if", { arg msg;
			var p = msg[1].asInteger;
			if (p >= 0 and: { p < 6 }) {
				sends[p] = msg[2].clip(0, 1);
				if (p == 3) { ride.set(\send, sends[3]) };
			};
		});

		this.addCommand("mic", "i", { arg msg;
			if (msg[1].asInteger > 0) {
				if (ear.isNil) { ear = Synth.head(grpE, \repartie_ear, [\micgain, micGain, \gate, gate, \thresh, thresh]) };
			} {
				if (ear.notNil) { ear.free; ear = nil };
			};
		});
		this.addCommand("micgain", "f", { arg msg;
			micGain = msg[1].clip(0, 16);
			if (ear.notNil) { ear.set(\micgain, micGain) };
		});
		// how far above the room's floor a note must stand (a ratio)
		this.addCommand("gate", "f", { arg msg;
			gate = msg[1].clip(1, 10);
			if (ear.notNil) { ear.set(\gate, gate) };
		});
		this.addCommand("thresh", "f", { arg msg;
			thresh = msg[1].clip(0.01, 2);
			if (ear.notNil) { ear.set(\thresh, thresh) };
		});

		this.addCommand("fx", "sf", { arg msg;
			var k = msg[1].asSymbol;
			if ([\room, \damp, \bass, \treble, \comp].includes(k)) { master.set(k, msg[2]) };
		});
		this.addCommand("space", "f", { arg msg; master.set(\space, msg[1].clip(0, 1)) });
		this.addCommand("level", "f", { arg msg; master.set(\level, msg[1].clip(0, 2)) });
	}

	free {
		if (osc.notNil) { osc.do(_.free); osc = nil };
		if (master.notNil) { master.free; master = nil };
		if (ear.notNil) { ear.free; ear = nil };
		if (grpS.notNil) { grpS.free; grpS = nil; ride = nil };
		if (grpE.notNil) { grpE.free; grpE = nil };
		[bus, sendBus].do({ arg b; if (b.notNil) { b.free } });
	}
}
