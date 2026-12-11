# Daniel_Open Pro Tools session

A REAPER extension that opens **Pro Tools sessions (`.ptx` and `.ptf`)** directly in REAPER.

**Current version: 1.11.** See the [version history](#version-history).

Choose **File > Open project**, select a `.ptx` or `.ptf` file, and REAPER opens it as a REAPER project. Your tracks, clips, fades, routing, automation, plug-in slots, mixer settings and surround panning come with it.

The Pro Tools session file is never changed.

---

## Contents

- [Features at a glance](#features-at-a-glance)
- [Installation](#installation)
- [How to use it](#how-to-use-it)
- [What is converted](#what-is-converted)
- [Plug-ins](#plug-ins)
- [Surround](#surround)
- [Differences between Pro Tools and REAPER](#differences-between-pro-tools-and-reaper)
- [What is not converted](#what-is-not-converted)
- [Compatibility](#compatibility)
- [Files that the extension writes](#files-that-the-extension-writes)
- [Version history](#version-history)
- [Credits](#credits)

---

## Features at a glance

- Opens `.ptx` (Pro Tools 10 and newer) and `.ptf` (Pro Tools 7 to 9) files from **File > Open project**, like any REAPER project.
- No Pro Tools needed. No other software or scripts needed.
- Works on **macOS, Windows and Linux**.
- Converts tracks, folder tracks, clips, fades, clip gain, MIDI, sends, buses, groups, VCAs, automation, tempo, markers, track colours and more.
- Converts multichannel and surround sessions (LCR, Quad, 5.0, 5.1, 7.0, 7.1, and Dolby Atmos formats such as 7.1.2): all channels, the Pro Tools surround panner, the LFE level and height on .2 paths. Main 5.x outputs get ReaSurroundPan.
- Routing works as in Pro Tools: what is silent in Pro Tools is silent in REAPER, and the report tells you why.
- Avid EQ3 and Dyn3 plug-ins become REAPER stock plug-ins with the same settings. Every other plug-in keeps its slot as a named placeholder.
- Writes a **conversion report** that lists what was converted and what needs a check.

---

## Installation

1. Download the file for your system:

   | System | File |
   |---|---|
   | macOS (Apple Silicon and Intel) | `reaper_daniel_open_protools_session.dylib` |
   | Windows (64-bit) | `reaper_daniel_open_protools_session-x64.dll` |
   | Linux (x86_64) | `reaper_daniel_open_protools_session-x86_64.so` |

2. Put the file in REAPER's `UserPlugins` folder:

   | System | Folder |
   |---|---|
   | macOS | `~/Library/Application Support/REAPER/UserPlugins` |
   | Windows | `%APPDATA%\REAPER\UserPlugins` |
   | Linux | `~/.config/REAPER/UserPlugins` |

   You can also open this folder from REAPER: **Options > Show REAPER resource path**, then open `UserPlugins`.

3. Install the placeholder JSFX with ReaPack: **Extensions > ReaPack > Browse packages**, then install **Daniel_Pro Tools plug-in placeholder** from the Daniel Kharrat repository. Without it, plug-ins that have no REAPER version show as missing.

4. Restart REAPER.

> **Tip:** Keep the `.ptx` in its Pro Tools session folder, next to the `Audio Files` folder. REAPER then finds the audio. This also works when the session was moved, or made on another computer: the extension uses the audio folder that really exists next to the session.

---

## How to use it

1. In REAPER, choose **File > Open project**.
2. Select the `.ptx` or `.ptf` file. Pro Tools sessions now show in the file list.
3. The session is converted and opens as a REAPER project.
4. When the conversion is finished, a short message tells you:
   - how many plug-ins have no REAPER version (placeholders)
   - any warnings, in plain words (a long list is cut: "...and 5 more (see the report)")
   - the name of the conversion report

### If the project already exists

If you open the same session again, a REAPER project with that name already exists. The extension asks you what to do:

| Button | Result |
|---|---|
| **Yes** (default) | Keeps the old project. The new one is saved as `Session (2).rpp`, `Session (3).rpp` and so on. |
| **No** | Overwrites the old project and its report. |
| **Cancel** | Opens nothing. |

**Yes** is the default, so a quick Enter never deletes your work.

---

## What is converted

### Session

| Pro Tools | REAPER |
|---|---|
| Sample rate | Project sample rate |
| Session start (for example 01:00:00:00) | Project start time |
| Timecode rate (23.976, 24, 25, 29.97, 29.97 drop, 30, 30 drop) | Project frame rate |
| Tempo and meter changes | Tempo map |
| Markers and memory locations | Markers and regions |
| Markers on marker rulers 2 to 5 (Pro Tools 2023.12 and newer) | Markers (REAPER has one marker ruler). The report lists them. |
| Track markers (Pro Tools 2023.12 and newer) | Markers (REAPER has no track markers). The report lists them. |
| Track comments | Project notes, and SWS track notes (if SWS is installed) |

### Tracks and mixer

| Pro Tools | REAPER |
|---|---|
| Audio, aux, MIDI, instrument, VCA and video tracks | Tracks in the same order |
| Basic folders and routing folders | REAPER folders, with the same tracks inside (see [Folder tracks](#folder-tracks)) |
| Mono, stereo and multichannel tracks (LCR, Quad, 5.0 to 7.1, Dolby Atmos formats 5.0.2 to 7.1.6, Ambisonics 1st to 3rd order) | Tracks with the same number of channels. The master gets enough channels too. |
| Track names and colours (exact Pro Tools colours) | Track names and colours |
| Volume, pan and mute | Volume, pan and mute. The stereo pan law is the same as Pro Tools (-3 dB in the middle, measured in Pro Tools and REAPER). |
| Surround panner | One send per speaker, or ReaSurroundPan (see [Surround](#surround)) |
| Stereo tracks with two pan knobs | Dual pan (normal pan when the knobs are at hard left and right) |
| Solo | Solo |
| Solo safe | Solo defeat |
| Hidden tracks | Hidden in the arrange view and the mixer |
| Inactive tracks | Muted, with the FX chain off |
| Master fader volume and inserts | Master volume and master FX chain |

### Routing

| Pro Tools | REAPER |
|---|---|
| Track output to a bus that an aux track uses as its input | Send to that aux track (the master send is off) |
| Output or send to a sub-path of a bus (for example `bMX.5.0`, `bMX.LFE`, `Rev.Stereo`) | Send to the aux track of the main bus, on the channels of that sub-path |
| Output or send to a part of a wider bus, or to a bus that is split over more aux tracks | Each aux track gets the channels that it uses in Pro Tools |
| Sends, with level, pan and mute | Sends, with level, pan and mute |
| Pre-fader and post-fader sends | Pre-fader and post-fader sends |
| Multichannel sends | Sends with all channels |
| Sends with FMP (Follow Main Pan) | Sends with the pan of the main output, automation included |
| Track output set to "no output" | Master send off: silent, as in Pro Tools (with a warning) |
| Output to a bus that no aux track uses and that goes to no hardware output | Master send off: silent, as in Pro Tools (with a warning) |
| Audio track that records from a bus (for example a stem print track) | Receives from the tracks that feed that bus. Record mode is "output" (multichannel for 3 or more channels), so it records what it receives. |
| Send to a bus that no aux track uses | A new, silent track with the bus name receives these sends (see [Buses with no aux track](#buses-with-no-aux-track)) |

### Clips and editing

| Pro Tools | REAPER |
|---|---|
| Clips (position, length, start offset) | Items |
| Clip names | Take names |
| Muted clips | Muted items |
| Fade-ins and fade-outs, with their shape and curve amount | Item fades, with their shape and curvature |
| Crossfades (equal power, equal gain, or no link) | Overlapping items with matching fades |
| Clip gain | Take volume |
| Clip gain lines | Take volume envelopes |
| Sync points | Snap offsets |
| Clip groups | Item groups |
| Clip loops | Looped items |
| Overlapping clips | Trimmed, so only the front clip plays, as in Pro Tools |
| Interleaved multichannel clips (for example a 5.1 file) | One item that plays all channels |
| Alternate playlists | Fixed item lanes (only the main playlist plays). This also works when an alternate playlist is the one that plays (track name `Name.01` and so on). |
| Elastic Audio | Playrate, and stretch markers for warp markers |
| Split-stereo clips (`.L` and `.R` files) | One item with two takes that play together (see [Split-stereo clips](#split-stereo-clips)) |
| Video track clip | Video item (file from the `Video Files` folder) |

### Automation

| Pro Tools | REAPER |
|---|---|
| Volume, pan and mute automation | Track envelopes |
| Volume trim automation | Trim volume envelope |
| Send level, pan and mute automation | Send envelopes |
| Surround panner and LFE automation | Send volume envelopes, or ReaSurroundPan envelopes |
| VCA fader automation | Volume envelope on the VCA leader |
| Plug-in automation (see [Plug-ins](#plug-ins)) | FX parameter envelopes. Lanes that never change are not used. |
| Plug-in Master Bypass automation | FX bypass envelope |

### Groups and VCAs

| Pro Tools | REAPER |
|---|---|
| Mix groups | Track groups that link volume, mute and solo |
| Edit groups | Track groups that link media edits |
| Edit and Mix groups | Both of the above |
| Inactive groups | Group name only, nothing linked |
| VCA master tracks (also the new VCA track type of Pro Tools 2023 and newer) | VCA leader, with the group members as VCA followers |
| VCA of an inactive group | The VCA still controls its members, as in Pro Tools |

REAPER has 32 track groups. If a session has more groups, only the first 32 are converted.

### MIDI

| Pro Tools | REAPER |
|---|---|
| MIDI clips | MIDI items |
| Notes (pitch, velocity, length) | Notes |
| Controllers (CC) | CC events |
| Pitch bend | Pitch bend |
| Program change | Program change |

---

## Plug-ins

Every Pro Tools insert keeps its **slot**, in the same order:

- **Avid stock plug-ins** below become REAPER stock plug-ins with the same settings.
- **Every other plug-in** becomes a placeholder with the Pro Tools plug-in name. The placeholder is the JSFX **Daniel_Pro Tools plug-in placeholder** (see [Installation](#installation)). It passes audio through unchanged. Replace it with the real plug-in.
- **Bypassed** inserts are bypassed in REAPER.
- **Inactive** inserts are set offline in REAPER.

Plug-in values are rounded, so REAPER shows clean numbers (1 Hz, 0.1 dB and so on).

### Converted plug-ins

| Pro Tools | REAPER | Settings | Automation |
|---|---|---|---|
| EQ3 7-Band | ReaEQ | All bands: type, frequency, gain, Q, on/off. High-pass and low-pass filters. Output gain. | Band gain, frequency and Q |
| EQ3 1-Band | ReaEQ | Filter type, frequency, gain, Q, output gain | Gain |
| Dyn3 Compressor/Limiter | ReaComp | Threshold, ratio, attack, release, knee, gain, side-chain filters | Threshold, ratio, attack, release, gain, knee |
| Dyn3 Expander/Gate, ratio 20:1 and up | ReaGate | Threshold, attack, hold, release, range, side-chain filters | Threshold, range, attack, hold, release |
| Dyn3 Expander/Gate, ratio under 20:1 | JS: Auto Expander | Threshold, ratio | Threshold |
| Dyn3 De-Esser | JS: De-Esser | Frequency | Frequency |

### Known limits of the converted plug-ins

- **EQ3:** ReaEQ has no 6 dB/oct or 18 dB/oct filters, so the next steeper slope is used. Input gain is added to the ReaEQ output gain. Shelves and pass filters can be a little different from Pro Tools.
- **Dyn3 Compressor:** ReaComp is set to peak detection, as Dyn3 detects peaks.
- **De-Esser:** the REAPER De-Esser has threshold and ratio, not range. Set the threshold by ear.
- **Expander:** the Auto Expander has no range, attack, hold or release. Its ratio works a little differently.
- **Automation with no REAPER target:** EQ high-pass and low-pass frequency, input and output level, De-Esser range.

Each of these shows in the conversion report, on the plug-in it applies to.

---

## Surround

The extension converts Pro Tools surround mixes. This was checked in Pro Tools 12.5 HD: a test tone was recorded through each panner setting, and the levels were compared with the converted REAPER project. All match within 0.02 dB.

### Channel order

Pro Tools and the converted project use **film order**:

| Format | Channels |
|---|---|
| LCR | L C R |
| Quad | L R Ls Rs |
| 5.0 | L C R Ls Rs |
| 5.1 | L C R Ls Rs LFE |
| 7.0 | L C R Lss Rss Lsr Rsr |
| 7.1 | L C R Lss Rss Lsr Rsr LFE |
| 7.1.2 | L C R Lss Rss Lsr Rsr LFE Lts Rts |

Dolby Atmos formats (5.0.2 to 7.1.6) have the bed channels first, then the height channels.

The extension does not change your hardware outputs. Set the master's outputs to your speakers.

### The surround panner

A mono or stereo track (or send) that goes to a surround path has a surround panner in Pro Tools. The extension converts all its controls:

- front, rear and front/rear position
- centre %
- side % (7.0 and 7.1)
- front, rear and front/rear divergence
- the LFE level (5.1 and 7.1)
- height on 5.0.2, 5.1.2, 7.0.2 and 7.1.2 paths
- the automation of all of these

The pan law is the Pro Tools pan law, measured in Pro Tools.

### Height (Dolby Atmos formats)

On a path with height speakers, the Pro Tools panner has six more controls: height, size, height enable, height mode, zone mask and speaker snap.

**Height** is converted on paths with 2 height speakers (5.0.2, 5.1.2, 7.0.2, 7.1.2). This was measured in Pro Tools Studio 2024.6 on a 7.1.2 path: a test tone was recorded with height from 0 to 97 % and front position from -94 to +97. The converted project matches within 0.6 dB (levels above -20 dB):

- the bed speakers get the normal pan, times cos(height)
- the two height speakers get sin(height), panned left/right by the front position (constant power)
- height 0 to 100 % is 0 to 90 degrees

**Not converted (listed in the report as warnings):**

- size, height mode, zone mask and speaker snap
- height enable off
- height on paths with 4 or 6 height speakers (5.0.4 to 7.1.6). Pro Tools Studio cannot make these paths, so they were not measured.

Not measured: height when the front/rear position is not fully front. A blend of front and rear position is used for the height speakers.

### Two ways to convert a panner

**1. ReaSurroundPan.** A track's main output gets a ReaSurroundPan on the track when the pan is simple:

- the source is mono or stereo
- the path is 5.0 or 5.1
- divergence is 100 (no divergence)
- centre % is 0 or 100
- front and rear position are the same, or the pan stays fully front or fully rear

Then you can move the pan in REAPER with the ReaSurroundPan window. Its output pins are set to film order. Its automation becomes ReaSurroundPan envelopes.

**2. One send per speaker.** All other cases (sends, divergence, centre % between 0 and 100, LCR, Quad, 7.0, 7.1, Dolby Atmos formats) become one send per speaker. Each send has the level of that speaker. Pan automation becomes send volume envelopes. The sound is the same as in Pro Tools, but to change the pan you change the send levels.

Why two ways: ReaSurroundPan has a different law for divergence and for centre % between 0 and 100. For these cases only the sends give the Pro Tools sound.

On a track with a surround panner, the REAPER track pan stays at centre, 0 dB. The surround panner does the panning.

---

## Differences between Pro Tools and REAPER

Pro Tools and REAPER do some things differently. This is how the extension handles each difference.

### Split-stereo clips

Pro Tools can play a stereo clip from two mono files (`.L` and `.R`). A REAPER take plays one file, so each clip becomes **one item with two takes**:

- the L file, panned hard left
- the R file, panned hard right
- "Play all takes" is on, so both play at the same time

You move and cut it as one item. No new audio files are made.

### Buses with no aux track

In Pro Tools you can send audio to a bus that no aux track uses as its input. You hear nothing from that bus.

To keep this routing, the extension makes a new track with the bus name. It receives all the sends to that bus. The track has:

- no input
- no colour
- volume at -inf
- no master send

It is silent, as in Pro Tools. To hear it, raise its volume and turn on its master send. The end message and the report list each of these tracks.

### Folder tracks

Pro Tools basic folders and routing folders become REAPER folders, with the same tracks inside and the same nesting.

- **Basic folder:** a REAPER folder track. It does not change the sound (0 dB, no plug-ins).
- **Routing folder:** an aux track in Pro Tools. It becomes a REAPER folder track that receives the tracks inside it.

In REAPER, every track inside a folder sends its master send through the folder track. In Pro Tools, a track inside a routing folder can output somewhere else. When a track inside a routing folder does not output to that folder, the routing folder stays a normal track (not a folder), so the sound stays the same. The report says which folder and which track.

### Silent tracks

Some Pro Tools tracks make no sound: their output is "no output", or their output bus goes to no aux track and no hardware output. In REAPER these tracks have the master send off, so they stay silent. The end message and the report list them with the reason.

### Other differences

| Pro Tools | REAPER |
|---|---|
| Master fader inserts are post-fader | Master FX are pre-fader |
| Inactive tracks | REAPER has no inactive tracks: the track is muted and its FX chain is off |
| Surround panner | ReaSurroundPan or one send per speaker (see [Surround](#surround)) |
| Track records from a bus | REAPER has no bus inputs: the track receives from the tracks that feed the bus and records its output |
| 30 drop frame | REAPER has no 30 drop: 30 fps is used |
| More than one master fader | REAPER has one master: only the first master fader's inserts are converted |
| Routing folder with a track that outputs elsewhere | Not a REAPER folder (see [Folder tracks](#folder-tracks)) |
| Marker rulers 2 to 5, track markers | Normal markers on the one REAPER marker ruler |

---

## What is not converted

- Settings of third-party and other non-Avid plug-ins (they become placeholders)
- Virtual instruments: put an instrument on each MIDI or instrument track
- Side-chain key inputs
- Track inputs from hardware (record inputs): set them in REAPER
- Hardware outputs of the master: set them in REAPER
- Surround panners of sources with more than 2 channels
- Dolby Atmos panner size, height mode, zone mask and speaker snap, and height on paths with 4 or 6 height speakers
- Track heights and window layout
- Group attributes other than volume, mute, solo and media edits
- Sessions from Pro Tools 5 and 6 on old PowerPC Macs

---

## Compatibility

| | |
|---|---|
| REAPER | 7 or newer (fixed item lanes need REAPER 7) |
| macOS | 10.15 or newer, Apple Silicon and Intel |
| Windows | 64-bit |
| Linux | x86_64, glibc 2.17 or newer |
| Pro Tools sessions | `.ptx` from Pro Tools 10 and newer. Tested with Pro Tools 12.5 HD (Windows), 2021.7 (macOS), 2023.9 Ultimate sessions and Pro Tools Studio 2024.6 (macOS). |
| Older sessions | `.ptf` from Pro Tools 7 to 9: audio and MIDI clips. Tested only with the open-source ptformat test sessions. |
| ReaPack | To install the placeholder JSFX |
| SWS (optional) | Needed only for track notes from Pro Tools track comments |

The Pro Tools session format is not public. If a session from another Pro Tools version does not convert correctly, please open an issue and add the conversion report.

---

## Files that the extension writes

| File | Where | What |
|---|---|---|
| `Session.rpp` | Next to the `.ptx` or `.ptf` | The converted REAPER project |
| `Session - conversion report.txt` | Next to the `.ptx` or `.ptf` | What was converted, what was not, and what needs a check |

The Pro Tools session file and the audio files are never changed.

### The conversion report

The report has these parts:

- **Converted:** counts of tracks, items, fades, sends, markers, plug-ins and so on. Sessions with surround panners also show how many ReaSurroundPan instances were made. Sessions with folders show how many REAPER folders were made.
- **Not converted:** what the extension cannot convert
- **Warnings:** things that need your attention
- **Stock plug-ins:** each converted plug-in with its settings. Lines that start with `!` need a check.
- **Groups, VCAs and track states:** also VCAs of inactive groups, and tracks that record from a bus
- **Muted clips:** check that these are muted in Pro Tools too
- **Audio files outside the session folder**
- **Tracks:** each track with its volume, pan, output, sends and inserts (-inf is shown as -inf), and the folder it is in

Long lists in the report are cut to keep it readable.

---

## Version history

**1.11**
- Folder tracks: basic folders and routing folders become REAPER folders, with the same nesting. See [Folder tracks](#folder-tracks).
- Basic folders no longer show a false "soloed" state.
- Channel formats are read exactly: LCR is 3 channels, 7.0 and 7.1 aux and master tracks have all channels, and the Dolby Atmos formats (5.0.2 to 7.1.6) and Ambisonics (1st to 3rd order) have the right number of channels.
- Dolby Atmos paths (for example 7.1.2): the height channels are part of the path. Panner height on paths with 2 height speakers is converted. See [Height](#height-dolby-atmos-formats).
- Markers on marker rulers 2 to 5 and track markers (Pro Tools 2023.12 and newer) become markers. The report lists them.
- Tick-based audio tracks: clip and fade positions are converted with the tempo map. Before, these clips were about 241 days into the project.

**1.10**
- Surround: the Pro Tools surround panner is converted for LCR, Quad, 5.0, 5.1, 7.0 and 7.1 (position, centre %, side %, divergence, LFE level, and their automation). Main outputs with a simple pan get ReaSurroundPan. See [Surround](#surround).
- Routing through sub-paths of a bus (for example `bMX.5.0`, `bMX.LFE`) now reaches the right aux track, on the right channels.
- Tracks with no output, or with an output bus that goes nowhere, are silent as in Pro Tools, with a warning.
- Sends with FMP (Follow Main Pan) use the pan of the main output.
- Tracks that record from a bus (stem print tracks) receive from the tracks that feed the bus and record their output.
- Pro Tools 2023 VCA tracks are read as VCA.
- Plug-in automation lanes that never change are not used.
- Report: -inf instead of -144 dB, long lists cut, VCAs of inactive groups shown, track inputs and surround panners listed.

**1.9**
- Multichannel tracks (5.0, 5.1, 7.1 and more): tracks, master and sends get all channels. Interleaved multichannel clips play all channels.
- Alternate playlists are found also when an alternate playlist is the one that plays.
- Offline audio files fixed: the audio folder that really exists next to the session is used.
- Pro Tools 7 to 9 sessions (`.ptf`): audio and MIDI clips.

**1.8**
- Plug-in values are rounded, also in automation.
- Split-stereo clips become one item with two takes.
- Sends to a bus with no aux track go to a new silent track with the bus name.
- The placeholder JSFX is installed with ReaPack.

---

## Credits

- **Daniel Kharrat**: extension, converter, and analysis of Pro Tools sessions.
- **ptformat** by Damien Zammit (LGPL): the session decryption and basic block layout come from this open-source project.
- **Lua 5.4** (MIT licence), Copyright © 1994–2024 Lua.org, PUC-Rio.
- **REAPER SDK** by Cockos.

Pro Tools, EQ3 and Dyn3 are trademarks of Avid Technology. This project is not made by, or connected with, Avid or Cockos.

If this extension saves you time, you can support it on [Ko-fi](https://ko-fi.com/danielkharrat).
