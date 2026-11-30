# Music

**Original music, rendered, not sampled.** Every track here is composed and
synthesised by `tools/audio/render_music.py` (Stage 6 E2): additive models of
sitar (with jawari bloom), tanpura drone, harmonium, tabla, dholki, tasha and
dhol, playing seeded pentatonic raga phrases (Bhupali, Durga, Megh flavour,
Shivranjani) over tala grooves (teental, keherwa, folk dholki, dhol). No
recordings, samples, loops or melodies from anyone else are involved, and no
film or commercial songs (game-design-document.md, asset-repository-plan §6).
Licence: same as the project.

| File | Used as | Raga / groove | Length |
| --- | --- | --- | --- |
| `title_ghat_dawn.ogg` | Menu score; also on Sur Sangam | Bhupali, teental | 96 s |
| `sur_bhupali_raat.ogg` | Sur Sangam 98.3 FM | Bhupali, teental | 88 s |
| `sur_durga_sham.ogg` | Sur Sangam 98.3 FM | Durga, keherwa | 80 s |
| `sahyadri_jatra.ogg` | Sahyadri Lok 92.7 FM | Shivranjani, dholki + tasha | 72 s |
| `sahyadri_ghat_varta.ogg` | Sahyadri Lok 92.7 FM | Durga, dholki + tasha | 70 s |
| `dakkhan_highway.ogg` | Dakkhan Express 104.1 FM | Megh, dhol + bass | 78 s |
| `dakkhan_night_haul.ogg` | Dakkhan Express 104.1 FM | Bhupali, dhol + bass | 80 s |

Stereo, 32 kHz Ogg Vorbis, about -17 dBFS RMS with peaks under -1.5 dBFS.
Imported with loop **off**: `MusicDirector` chains the tracks itself.
Stations and RJs (`game/Data/Audio/radio.json`) are fictional.

Re-render (deterministic; same seeds give the same tracks):

    /tmp/audiovenv/bin/python tools/audio/render_music.py [--track ID]

A commissioned score or licensed track can replace any file; record its
licence here and keep the `radio.json` entry.
