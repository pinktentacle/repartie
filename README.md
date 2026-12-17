# répartie

![the opening: a phrase said in one bubble, answered upside down in the other](screenshots/opening.png)

Trade fours with the norns. A small band keeps time (walking bass, ride,
hi-hat on two and four) over a form you choose: a blues in F, a minor
blues, rhythm changes, a modal vamp in D dorian. You play four bars;
the norns answers by *developing your idea*, the way a jazz musician
answers in a chase: the same rhythm with other notes, your motif in
sequence up the changes, your phrase turned upside down, moved by an
eighth, slowed down, a fragment of it repeated as a riff, and now and
then a quotation. It names what it did on the screen ("inversion",
"sequence +2"), and you see its answer grow out of your phrase. Then it
takes up what you answer back: it remembers its own last motif, notices
when you take it up, and echoes it when you don't. It works on the
notes, not on the sound.

Play a MIDI keyboard, the grid, or an instrument on the microphone. No
instrument at hand? A demo soloist plays your part until you play a
note.

## Install

- **norns-js**: open the scripts store (the bag button, top right), find it on the *made for
  norns-js* shelf, press **get**, then **restart** when the page asks.
- **norns**: in maiden, `;install https://github.com/pinktentacle/repartie`,
  then SYSTEM > RESTART once so its engine is loaded.

To play on the microphone in a browser, the page asks for it the first
time you turn **an instrument on the mic** on (in the parameters).

## Play

The opening plays a phrase and its answer, then builds the title with their
notes. Any key skips it.

![the title](screenshots/title.png)

| | |
|---|---|
| K3 | start the band (a count-off), stop |
| K2 | the demo soloist on / off |
| E1 | page: the talk, the chart |
| E2 | tempo |
| E3 | the form (while playing: from the next turn) |
| K1 + E2 | trade 2, 4 or 8 bars |
| K1 + E3 | boldness |
| K1 + K2 | its voice: vibraphone, breathy reed |
| K1 + K3 | your sound: rhodes, piano, none |

**The talk.** Two speech bubbles: yours on top, its tail toward you on
the left; the norns' below, its tail on the right. The one whose turn it
is lights up, with the bar of the turn in big figures beside it and the
four beats under. Your phrase is drawn as you play it: each note a dash
at its pitch and length, joined by its contour. When the norns' turn
comes, its notes fly out of yours to where the device puts them, then
settle onto the harmony; they light up as they are played. Its device is
written over its bubble, and drawn: the axis of an inversion, the steps
of a sequence, the repeats of a fragment, the arrow of a displacement,
quotation marks. While you play, the norns "types" in its bubble. The
header shows the chord, the next chord, the bar of the form and the
tempo; the strip at the bottom is the form, a cell per bar, the norns'
bars lighter, the bar being played white.

Press K3 and the band counts in, for one bar or two (*count-off*). In the box
in the middle, the big figure is the beat being counted, the dots are the
beats of the whole count-off, and the words say who plays first.

![the count-off, two bars: one... two... one two three four](screenshots/countoff.png)

Then it is your turn. Your four bars are drawn in the top bubble, named *you*,
and the bar of your turn is the big figure on the left. The dotted lines are
the bar lines, and the solid line is where you are. In the bubble below, the
three dots at the lower right mean that the norns is typing its answer.

![you play: your four bars live in the top bubble, the bar of your turn on the left](screenshots/you.png)

Then the norns answers. The name of its device is written over its bubble,
and its answer is drawn there. In an **inversion**, your phrase is turned
upside down around its first note: the dotted line is that axis.

![an inversion: the answer is your phrase mirrored around its first note (the dotted axis), fitted to the chords](screenshots/inversion.png)

In a **sequence**, the motif comes again on each new chord, a step higher
(here *+1*): the small marks under the notes are the steps.

![a sequence: the motif again a step higher on each new chord (the steps marked under it)](screenshots/sequence.png)

In a **displacement**, your phrase comes back with the same shape but later,
here by an eighth: the small arrow under it shows the shift.

![displaced: the same contour, an eighth later (the arrow under it)](screenshots/displaced.png)

In a **quotation**, the answer begins with a known tune, here Frère Jacques,
shown between quotation marks, and your motif follows it.

![a quotation, then your motif: Frère Jacques](screenshots/quote.png)

**The chart.** The chords of the chorus (twelve bars at a time for
rhythm changes), whose bars they are, the bar being played filling as it
goes; under it, what the norns heard in your last phrase (how many
notes, its shape, its range) and what it said. Each box is a bar. Where a
bar has two chords, the first is at the top left and the second at the bottom
right. The white frame is the bar being played. The tempo is at the top right.

![the chart: whose bars they are (the norns' lighter), the bar being played, what was heard and said](screenshots/chart.png)

**Playing.** Start with K3: the demo plays your first four bars and the
norns answers. Play anything and you have the floor: the demo stops,
your next four bars are heard. A note in the last half beat before your
turn counts as a pickup into it. Notes are heard on the beat's grid
(eighths and triplets, sixteenths when the swing is straight); in a
chord, the top note. The pedal (CC 64) holds your sound.

**The grid** (64, 128 or 256) is a keyboard: rows a fourth apart (a
guitar's or a bass's layout), the lowest note at the bottom left (C3 by
default, C1 on a 256, whose sixteen rows go further down and up). The
current chord is lit on it: its root brighter, its other tones, its scale
dimly; the keys you press, and the notes the norns plays, flash.

**The mic.** For a monophonic instrument (a voice, a horn, a whistle):
turn **an instrument on the mic** on. The ear takes its level from the
room's quiet, so a quiet microphone (a phone's) needs no **mic gain**;
lower **mic sensitivity** if the room alone makes notes, raise it if
soft notes are missed. Headphones, or the band low, keep the band out of
the microphone.

## How it works

**The band.** Each bar is planned in Lua a beat ahead, on a straight
grid, and swung when it is planned: by default the swing narrows as the
tempo rises (about 2.1:1 at 120, 1.5:1 at 200), as measured in jazz
drummers by Friberg and Sundström (Swing ratios and ensemble timing in
jazz performance, *Music Perception*, 2002); the soloists sit a little
behind the downbeats and on time on the offbeats, as they found. The
events go to a queue that the script's clock plays 100 ms ahead. The
bass walks: the root on a chord's first beat, a chord tone or a step of
the scale between, and on the beat before a change a note leading into
it (a half step, the fifth, or a step). The ride plays *ding, ding-ga
ding*, the bell at the top of the form, the hi-hat on two and four, a
feathered bass drum, a few snare comments, and a set-up figure at the
end of each turn. A guitar four to the bar can be added.

**Hearing a phrase.** Each note is placed on the swung grid it was meant
for: the nearest of the beat, its swung eighth, its triplets (sixteenths
when the swing is straight); a note on a triplet's first third makes the
offbeat after it the triplet's last. The phrase is then analysed: its
range, its contour (rising, falling, an arch, a valley, zigzag, level),
how many notes fall off the beat, its density, its cells (split at a
rest of more than half a beat or a long note), its motif (the first
cell), its tail (the last), and whether a cell comes back as a riff.

**The answer.** A device is chosen by weights that depend on the
phrase and on *boldness*: few notes call a sequence, a riff a fragment, a
busy phrase an augmentation; boldness favours inversion, retrograde and
new notes; never the same device twice in a row. The devices:

- **rhythm, new notes**: your rhythm kept, the contour kept or turned
  over, the steps changed, starting elsewhere
- **sequence ±k**: your motif repeated k steps of the scale higher or
  lower each time, following the changes
- **inversion**: each interval turned over around your first note
- **retrograde**: your notes backwards, on your rhythm
- **displaced 1/8** or **1 beat**: your phrase later, its accents moved
- **augmentation**: the first half of your phrase twice as slow
- **diminution**: twice as fast, then again a step higher
- **fragment xN**: your last cell repeated as a riff across the bar line,
  moved onto each chord
- **quote**: a few bars of a public-domain tune (Frère Jacques, Mary Had a
  Little Lamb, Twinkle Twinkle, Ode to Joy, Auld Lang Syne, Jingle Bells,
  the Habanera, In the Hall of the Mountain King, the Funeral March),
  major or minor to suit the chord, its intervals exact; then, if there
  is room, your motif. Not in the first two answers nor within three
  answers of the last quote; otherwise a chance of one in seven (*now
  and then*) or one in three (*often*)

Then every note is fitted to the chord under it, as an improviser thinks
of chord-scales (mixolydian on a dominant, dorian on a minor seventh,
the altered scale on an altered dominant, locrian ♮2 on a half-diminished,
whole-half on a diminished): a chord tone on beats one and three and on
long notes, a tone of the scale elsewhere, the direction of each step
kept; the whole answer is moved by octaves into its voice's range; and a
weak eighth before a chord tone on the beat sometimes becomes its half-
step neighbour, a bebop approach (more often when bold). A short answer
goes on with a lick of its own.

**Memory.** The norns keeps the first cell of its last answer as *its
motif*. If your phrase takes it up (the same intervals within a
semitone, the same rhythm) it says so ("you took up my idea") and leans
to sequences and fragments; if not, its answer may end with its motif
again, on the chords where it falls ("+ my motif"). The demo soloist
does the same: half the time it starts by taking up the norns' motif. So
the trading is a dialogue, not a loop. If nothing was played, the norns
plays a lick of its own, then goes on developing its own idea.

**Background.** Trading with a program is an old idea: Biles's GenJam
(from 1994) traded fours with a trumpeter, answering with mutations of
what it had just heard (reversed, inverted, transposed, sequenced), and
Impro-Visor, from Harvey Mudd College, has an active trading mode. The
devices are those that Schuller heard Sonny Rollins build a solo from in
*Sonny Rollins and the Challenge of Thematic Improvisation* (*The Jazz
Review*, 1958): a motif kept and transformed rather than a string of
licks.

**The mic** (an extra). The engine follows the pitch (an autocorrelation
pitch follower, with how clear the pitch is) and the loudness 30 times a
second, and marks onsets with a spectral detector. A note starts at an
onset, or after three voiced frames (a soft start), or when the pitch
moves for three frames (a slur); it ends after three quiet frames. The
times come back on the engine's clock, matched to the script's by the
smallest delay seen.

**The sounds** (all made in the engine, nothing sampled). The norns
answers on a vibraphone (an aluminium bar's first three modes, tuned 1 :
4 : 10, the high ones brighter and shorter when struck harder, and the
motor's tremolo, slow or fast, the damper falling after each note) or a
breathy reed (a reed that closes as the breath rises, the bore's
formants, the air hissing through it, a scoop into tongued notes, a
late vibrato, slurred when the notes touch). Your notes sound on an
electric piano (a tine: its bark when struck hard, its high ping, the
pickup's even harmonics) or a piano (a stiff string's partials, a felt
hammer, two strings beating), up to twelve at once, or not at all if
you bring your own sound. The bass is an upright's plucked string; the
ride is one cymbal of sixteen modes, its wash growing as it is played;
one reverb for all.

## Measured

In norns-js, with the engine and the demo soloist: RMS 0.085 to 0.09 at
120 bpm, 0.10 at 200 bpm with busy drums, the reed and the guitar;
peaks under 0.75. The engine at 2 % CPU on average, 3 % at its peak.
The ear, fed a synthetic phrase through the input: every pitch right,
eight notes of eight found loud and soft, eight repeated notes heard
apart, a held note with a strong tremolo heard as one note. A
synthetic voice on the microphone at -45 and at -55 dBFS in a -65 dBFS
room: 14 notes each time (none without the lift); at -20 dBFS in a -45
dBFS room the same 14 notes as without it; the room alone, none.
What was not tested here: a real keyboard, an instrument on the
microphone, and whether its answers please your ear -- **that is for
you to say**.

## Parameters

- **repartie**: form, tempo, trade (2, 4, 8 bars), who starts, count-off
  (1 or 2 bars), swing (auto by tempo, straight, light, medium, triplet,
  hard), boldness, quotations (never, now and then, often), transpose
- **the norns**: its voice (vibraphone, breathy reed), vibraphone motor
  (off, slow, fast), its level, its reverb
- **you**: demo soloist, your sound (rhodes, piano, none), your level,
  midi in, midi channel, grid's lowest note, an instrument on the mic,
  mic gain, mic sensitivity, your latency (ms, to place your notes where
  you meant them when your instrument or interface is late)
- **the band**: bass (off, walking), drums (off, light, busy), guitar
  (off, four to the bar), and their levels
- **effects**: reverb, reverb size, compression, bass, treble, level
- **midi out**: the norns' answers on a MIDI device and channel

The microphone is never recorded: the engine only follows its pitch and
loudness as it comes, and nothing of it is written anywhere. It is off
each time the script starts, and the demo soloist on. The other
settings are kept in `dust/data/repartie/` when the script closes.

## Licence

MIT.
