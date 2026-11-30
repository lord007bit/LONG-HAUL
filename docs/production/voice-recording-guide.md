# Voice Recording Guide

**Status:** the slot is built and tested (Stage 6 follow-up). **No recordings ship yet.** Every dialogue line and every radio-host (RJ) line is text only.
**Why:** the Stage 6 review (2026-11-29) said: "No voice acting is fine, but make dialogue and radio host lines swappable for real recordings later, like the engine sounds, and write a guide."
**Audience:** voice directors, actors, sound editors, the audio implementer, and the reviewer who approves a recording drop.
**Companion guide:** `recorded-engine-sound-guide.md` covers engine sound the same way.

This guide covers:

- how the game finds and plays a recording;
- what to record, and how to get the script;
- how to record, edit and export a take;
- how to name files and add them to the repository;
- how to check a drop before merging;
- consent, credits and localization.

---

## 1. How the slot works

| Part | File | What it does |
|---|---|---|
| Player | `game/Game/Audio/voice_lines.gd` (`VoiceLines`) | Finds a recording for a localization key in the current language. Plays it on the **Voice** bus and tells the music to duck. Text-only when nothing is found. |
| Dialogue hook | `game/UI/Screens/dialogue_screen.gd` | When a conversation shows a new line, it asks `VoiceLines.say(line_key, speaker)`. The line's text stays on screen as the subtitle. Closing the journal stops the line. |
| Radio hook | `game/Game/Audio/music_director.gd` | When the radio introduces a new track, the RJ line shows as a toast and `VoiceLines.say(rj_key, "rj.<station>", track)` is called. The music ducks by 9 dB while the RJ speaks. |
| Volume | `SettingsService.AUDIO_BUSES` | The **Voices** slider in Settings → Audio controls the Voice bus. |
| Lint | `tools/audio/voice_lines.py check` | Runs in `tools/test.sh` and CI. It catches wrong names, languages, formats and duplicates (§6). |
| Tests | `game/Tests/Unit/Audio/test_voice_lines.gd`, `game/Tests/UI/test_career_screens.gd` | Cover lookup, language fallback, RJ track takes, preview overrides, speaker gain, the music duck, and a dialogue line being spoken once with its subtitle. |

### 1.1 Where the game looks

A recording is keyed by the **localization key** of the line, plus the language:

```
user://voice/<lang>/<KEY>.<ext>              preview folder (checked first)
res://Assets/Audio/Voice/<lang>/<KEY>.<ext>   shipped recordings (game/Assets/Audio/Voice/ in the repo)
```

- `<lang>` is the language code: `en`, `hi`, `mr`, `ur`, `kn`, `te`… The region is ignored, so `en_IN` uses `en`.
- `<ext>` is `ogg` (preferred), `wav` or `mp3`. If more than one exists, `ogg` is used first. The lint refuses two formats for one line.
- The key is the same key the translators see in `MasterText.csv` / `WorldText.csv`, for example `DLG_CH01_KEYS_001` or `WORLD_RADIO_SUR_SANGAM_RJ_01`.

The **preview folder** lets an actor or director hear a take in the game without re-importing the project. Copy files into the `voice/<lang>/` folder inside the game's user data folder: `%APPDATA%/Godot/app_userdata/LONG HAUL — Trucking Empire/` on Windows, `~/.local/share/godot/app_userdata/LONG HAUL — Trucking Empire/` on Linux (Settings and photos live there too). They override the shipped files, and they are never committed.

### 1.2 Language order and fallback

1. The current UI language is tried first.
2. Then the manifest's `fallback_language` is tried (`en` by default).
3. If neither has a file, the line is text only.

So with only English recorded, a Hindi player hears the English actor under Hindi subtitles. If the team prefers silence, set `"fallback_language": ""`. With the pseudo-locale (a test language), only the fallback is used.

### 1.3 Manifest

`game/Assets/Audio/Voice/voice.json` is optional. It never changes *which* file plays; it only sets loudness and the fallback:

```json
{
	"version": 1,
	"fallback_language": "en",
	"speakers": {
		"char.datta": { "gain_db": -1.5 },
		"rj.sahyadri_lok": { "gain_db": 0.5 }
	}
}
```

Speaker ids:

- **Dialogue:** the `_speaker` column of the line in `MasterText.csv`, for example `char.datta`.
- **Radio:** `rj.<station id>` from `game/Data/Audio/radio.json`: `rj.sur_sangam` (RJ Meera), `rj.sahyadri_lok` (RJ Pandu), `rj.dakkhan_express` (RJ Salim).

Use `gain_db` only to even out actors recorded in different sessions. Fix the loudness of the files first (§4.3).

### 1.4 Rules while playing

- Only one line plays at a time. A new line replaces the one playing; clicking *Continue* moves on at once.
- Each dialogue node plays once. Reopening the journal on the same node does not repeat it.
- The text is always shown. A recording never replaces a subtitle, so accessibility and localization do not depend on audio.
- If a file is broken or cannot load, the game warns once and shows the text. A missing recording is never an error.
- Headless runs (CI, tools) find the files but never start playback.

---

## 2. What to record

### 2.1 The lines

| Kind | Keys | Count today | Speaker ids |
|---|---|---|---|
| Story and side dialogue | `DLG_CH01_*` … `DLG_CH06_*`, `DLG_SIDE_*` with a `char.<id>` speaker | 245 | 22 characters (`char.datta`, `char.anwar`, `char.patil`, `char.kavita`, …) |
| Radio hosts | `WORLD_RADIO_<STATION>_RJ_01..03` (in `WorldText.csv`) | 9 | `rj.sur_sangam`, `rj.sahyadri_lok`, `rj.dakkhan_express` |

Not voiced:

- the player's own choices, because the player character is silent;
- speaker names (`DLG_SPEAKER_*`);
- phone messages (`MSG_*`), which are texts on the phone screen;
- UI, toasts, quests and signs.

Run `python3 tools/audio/voice_lines.py coverage` to see the current count and how many lines are recorded in each language.

### 2.2 The script

Export a recording script straight from the localization data. Do not retype lines, because the text, the context and the character notes must match the game exactly.

```bash
# every line for one character, English
python3 tools/audio/voice_lines.py script --lang en --speaker char.datta > datta_en.csv
# the three radio stations, Hindi session
python3 tools/audio/voice_lines.py script --lang hi --radio > rj_hi.csv
# only what is still missing in Marathi
python3 tools/audio/voice_lines.py script --lang mr --missing > todo_mr.csv
```

Columns:

- `file`: the exact name to save, for example `en/DLG_CH01_KEYS_001.ogg`;
- `speaker`;
- `kind`;
- `en`: the English text;
- `context`: where the line is used;
- `translator_note`: the character bible note (age, region, register, how they address the player);
- `max_length`;
- `recorded`.

For another language, record from that language's text in the localization CSV once Stage L has filled it. The `en` column is reference only.

### 2.3 Characters and casting

The `translator_note` of every `DLG_SPEAKER_*` row is the casting brief. Examples:

- **Datta (father):** a retired Marathwada driver. Quiet, proud, carries guilt; calls the player *bala*.
- **Anwar Shaikh:** a Solapur mechanic with a Dakhni flavour. Playful, and honest about engines.
- **Patil Seth:** a charming, pragmatic businessman who cuts corners. Not a cartoon villain.

Follow `docs/stage-6/cultural-self-review.md`:

- cast speakers of the region and language each character comes from;
- no mock accents, no caricature;
- English lines are Indian English, not neutral American or British.

### 2.4 Radio hosts and the track name

The RJ text contains `{track}`, the song title shown on screen. A recording cannot say a changing title, so there are two kinds of take:

1. **Generic take** `WORLD_RADIO_SUR_SANGAM_RJ_01.ogg`. The RJ says the line and introduces "the next one" without the title. It is used for every track.
2. **Track take** `WORLD_RADIO_SUR_SANGAM_RJ_01__sur_durga_sham.ogg`. The same line, naming one track. It is used only before that track and wins over the generic take.

Track ids are listed under each station in `game/Data/Audio/radio.json`. The lint refuses a track take for a track that is not on that station.

Stations broadcast in their own language (`language` in `radio.json`):

- Sur Sangam: `hi`;
- Sahyadri Lok: `mr`;
- Dakkhan Express: `ur` (Dakhni).

An authentic drop records the RJ in the station's language and files it under that language code, *and* under `en` (or as the fallback) if the station should be heard in every UI language. The game, stations and RJs are fictional: never say a real station name, frequency slogan or brand.

---

## 3. How to record

| Setting | Value |
|---|---|
| Room | Treated booth or a dead room. Noise floor below −60 dBFS. No reverb tail (the game adds none; cab or room ambience comes from the scene). |
| Microphone | Large-diaphragm condenser or broadcast dynamic, 15–25 cm, pop filter. Use the same mic and distance for a character across sessions. |
| Format | 48 kHz, 24-bit, mono WAV for the master takes. |
| Level | Peaks around −12 to −6 dBFS while recording. Never clip. |
| Takes | Three usable takes per line. The director marks the pick. Record the generic RJ take, then one take per track. |
| Performance | Conversational, not "announcer", except for the RJs, who are warm FM hosts. Phone calls are performed close and quiet; the game does not add a phone filter. |
| Slate | Say the key at the start of each take (it is trimmed off), or keep a take sheet keyed by the `file` column. |

Do not record:

- brand or model names;
- real people's names;
- music, or a radio in the background;
- anything outside the script.

---

## 4. Edit and export

### 4.1 Edit

- Trim to **100 ms** of room tone before the first word and **200 ms** after the last.
- Remove clicks, breaths that distract and mouth noise. Keep natural breaths.
- Use no reverb, no EQ "phone" effect and no compression pumping. Light de-essing and gentle compression are fine.

### 4.2 Export for the game

| | Value |
|---|---|
| Format | **Ogg Vorbis**, quality 6 (about 160 kbps). WAV is accepted for short lines; avoid MP3 unless it is the only source. |
| Sample rate | 48 kHz (44.1 kHz accepted) |
| Channels | **Mono** |
| Name | Exactly `<KEY>.ogg` (or `<KEY>__<track>.ogg` for a radio track take), under the language folder |

### 4.3 Loudness

- Normalize every line to **−18 LUFS integrated** (dialogue) / **−16 LUFS** (RJs), with true peak at or below **−1 dBTP**.
- Measure with `ffmpeg -i line.ogg -af loudnorm=print_format=summary -f null -` or your DAW's loudness meter.
- Matched files mean `gain_db` in `voice.json` stays at 0 for almost everyone.

### 4.4 Godot import

The editor imports new `.ogg` files with **Loop off**, which is what a spoken line needs. Do not tick *Loop* in the Import dock; the lint refuses a looping voice file. Commit the `.import` file Godot writes next to each recording.

---

## 5. Add a drop to the repository

1. Put the files in `game/Assets/Audio/Voice/<lang>/`, one folder per language and no sub-folders.
2. Open the project in the Godot editor once, so the files are imported, and commit the `.import` files.
3. Add per-speaker gain to `voice.json` only if needed.
4. Run the checks in §6.
5. Add a row per session to the table in `game/Assets/Audio/Voice/SOURCE.md`: date, studio, director, language, speakers, line count, and the release form ids (§7).
6. Open a pull request titled `Voice: <language> <speakers>`, attaching the take sheet.

Large drops can follow the external-storage rules in `docs/production/asset-repository-plan.md` if the repository grows past its budget. The path convention does not change.

---

## 6. Check before merging

```bash
python3 tools/audio/voice_lines.py check       # names, languages, formats, duplicates, loops, voice.json
python3 tools/audio/voice_lines.py coverage    # what is recorded per language
GODOT=<godot> bash tools/test.sh               # full gate (includes the check and the voice tests)
```

The `check` step fails on any of these:

- a file whose name is not a voiced line (a typo, a removed line, a choice, a speaker name);
- a track take for a track that is not on that station;
- a language folder that is not a language code;
- a format other than ogg / wav / mp3, or an empty file;
- two files for one line in one language;
- a looping import;
- a broken `voice.json`, or one with an unknown speaker id.

Then listen in the game:

1. Drop the files in the preview folder (§1.1) or the repo folder.
2. Start a new career. The first conversation (Datta, chapter 1) opens in the journal (N by default). Each line should play once, with its subtitle.
3. Drive, and press V (default) to change the radio station. The RJ should speak when a new track starts, with the music ducked underneath.
4. Move the **Voices** slider in Settings and check that it changes only the voices.
5. Switch the UI language and check the fallback behaviour you chose (§1.2).

**Reviewer sign-off:**

- the line matches the subtitle word for word (or a planned variant);
- the casting fits the character brief;
- the loudness is matched;
- no clipping, room echo or background audio;
- the consent forms are on file.

---

## 7. Consent, credits and rights

- Every actor signs a **voice release** before the session. It must cover use in the game, trailers and localization, plus the right to edit. This is the same consent standard as `asset-repository-plan.md` §6.
- Ban synthetic voice cloning of a real actor unless that actor has signed a separate, explicit consent for it.
- Credit each actor (with their role) and the studio in the game credits and in `SOURCE.md`.
- Keep the raw session WAVs outside the repository, in the production archive, for re-edits.

---

## 8. Localization notes (Stage L)

- Translators keep the **key**; the audio file follows the key. Changing a line's meaning in English means re-recording, or deleting the old take, which the coverage report shows.
- When a line's English text changes after recording, delete its files in every language. A stale take that disagrees with its subtitle is worse than none.
- `max_length` limits the subtitle, not the audio. Long takes are fine: the line stays until the player continues.
