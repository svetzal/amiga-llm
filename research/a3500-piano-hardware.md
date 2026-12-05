# The A3500 piano on hardware

On 4 December 2026, Stacey's 25 MHz 68030 played the opening of Chopin's
Nocturne Op. 9 No. 2 with 16 simultaneous voices, eight velocity layers
and sustain pedal. Paula received all 1,100 buffers on time. This matters
musically. With four slots the player reassigned 91 sounding voices to new
notes in this passage. With 16 slots it reassigned 19. More of the earlier
notes could ring under the next attack.

## What the A3500 measured

The A3500 booted from a ZuluSCSI SD card with 2 MB chip RAM and 16 MB
motherboard fast RAM. Four unattended runs played the same 105 note-ons,
each at a different voice cap. Every run reached its cap. The deadline for
512 output samples at Paula period 128 on NTSC is 13,107 E-clock ticks,
about 18.3 ms. The table gives the slowest measured audio interrupt in
each run. The player also checked Paula's pending interrupt directly.

| Voice cap | Worst ticks | Late buffers | Voice steals |
| --------: | ----------: | -----------: | -----------: |
| 4         | 4,680       | 0            | 91           |
| 8         | 6,459       | 0            | 70           |
| 12        | 8,210       | 0            | 51           |
| 16        | 9,804       | 0            | 19           |

All four runs reported zero timed overruns, dropped voice changes and
clipped output values. At 16 voices the worst interrupt left about 4.6 ms
before the deadline. These figures cover the first 20 seconds of one score.

## Why the mixer changed

Lowering the sample-bank rate still produced audible breakup. The UI
continued running. In the older interpolating mixer, even the five-voice
scalar run with a progress bar missed 925 of 1,100 buffers. The first
miss came on note five with all five slots sounding. Processing score
events had finished. Paula was already waiting by the end of mixing on
351 blocks, and first became pending during output conversion on 574.
Pairing the voices in assembly missed 972 buffers on the same passage.

The hardware calibration gave us a cheaper way to fetch and scale a
sample. With 16 voices and the data cache on, the lookup-table benchmark
used about 75% of the buffer interval. Some multiply-based benchmark rows
reported negative worst times. Those rows cannot support a speed estimate.
Amiberry let us check the score and the audio output, but its timings had
led us to budget far more arithmetic per voice than the A3500 could do.

The demo quantizes the higher-rate bank to signed 8-bit samples. Each
voice takes the nearest source frame, looks up its scaled contribution,
and adds one word to one side. Slots alternate left and right, which puts
at most eight on either side. The inner loop handles four frames per
iteration and handles the remainder at note changes. This trades linear
interpolation and continuous stereo panning for longer-lived notes. It
keeps the velocity layers, pedal, envelopes and paired-channel 14-bit
Paula output. The screen draws a progress bar.

## The demo and the unresolved stop

The qualification image saved all four tests on the A3500. Its playlist
directory was empty. It wrote a song result only after finishing the
piece, so that run could not distinguish a launch failure from a stop
during the first song or a failed result write.

The demo boots directly into the 16-voice player, plays all ten scores in
sequence, and advances as soon as a piece finishes. In Amiberry the demo
finished all 12,568 Chopin buffers with zero late buffers and recorded
Bach's first buffer. Full-song playback and the transition on the physical
A3500 still need confirmation.

Inside DH0 the player writes these files in task context. The first two
hold 48-byte status headers. The final one holds the full 10,176-byte
record. Files with the same name are replaced on later passes.

| File under music/ | What a successful write establishes |
| --- | --- |
| boot | The executable opened DOS and entered startup. |
| NAME.started | The audio interrupt produced one or more score buffers. |
| NAME.stat | The player finalized the piece. Offset 88 flags a manual stop. |

Read big-endian longwords at offsets 16 (blocks), 28 (timed overruns),
32 (notes), 36 (steals), 224 (late buffers), 228 (first late block plus
one), 236 (voices at that miss), 240 (first late stage, 1 for score and
decay, 2 for mixing, 3 for output), 264 (peak voices) and 268 (cap).
Offsets beyond 47 require the full record.

## Reconstructing the installed edition

Start with the RDB image from the 16 kHz edition of EXP-006, the A3500
piano. Keep the scores, title and credits. The existing Make target
`piano3500-16k-image` builds the original interpolating edition.
The direct-boot edition uses the [lookup player](../examples/piano3500-lookup/piano.s)
and these transformations:

1. Read each big-endian signed 16-bit sample in `samples.bin`, padding
   included. Write one signed byte per word using
   `clamp((sample + 128) // 256, -128, 127)`. The bank shrinks from
   14,826,112 to 7,413,056 bytes.
2. In `piano.tab`, divide each sample record's byte offset by two. Sample
   lengths, loop positions and pitch steps are in frames and stay the same.
   The first sample record is at byte `144 + 256 * roots`. Records are
   16 bytes long. The header gives roots and sample counts at 10 and 12.
3. Generate `volume.bin` in row-major order. For each row 0 through 256
   and byte index 0 through 255, interpret the index as a signed byte,
   multiply by the row, divide by eight and round to nearest (ties to
   even). Store the result as a big-endian signed word.
4. Assemble with vasm 2.0f, the generated screen includes, and the
   parameters below. Place the executable at DH0:piano, create DH0:music,
   and set S:startup-sequence to `piano` followed by a newline. Name the
   RDB image `HD0.hda` on the AMIGA card.

Run from the directory containing the generated volume table, with
`repo` set to the project root:

```sh
"$repo/.tools/vasm/2.0f/vasmm68k_mot" -quiet -m68030 -Fhunkexe \
  -kick1hunks -nosym -I"$repo/runs/exp006-16k/m68030" \
  -DVOICES=16 -DBLOCK=512 -DPERIOD=128 -DFADE_STEP=32 -DSTOP_VOLUME=8 \
  -DLIMIT_BLOCKS=3277 -DOUTPUT_SHIFT=14 -DQUEUE=32 -DLOG=0 \
  -o piano "$repo/examples/piano3500-lookup/piano.s"
```

SHA-256 identifies the original artifacts. A repacked Amiga filesystem
can have different timestamps and block allocation.

```text
demo executable   ffbd871a253f4f0574c0b5359921702fdb07549f432442f214ffba133db98cbf
installed HD0.hda 47d8198660e481700ed08f96b28efee338a090f0c043d867a221c55e0ba93504
hardware test HDF e71af95b4b3040336f4721007b9418ce5521f3b4946481b6db5737e820444e15
```
