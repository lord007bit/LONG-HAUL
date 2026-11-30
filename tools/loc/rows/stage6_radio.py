"""Stage 6 (E2): music and the in-cab radio.

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage6_radio.py
ROWS -> MasterText.csv (HUD toasts, settings action name).
WORLD_ROWS -> WorldText.csv (station names, RJ lines and track titles are
heard on the radio inside the world; decision D-13).
Stations and RJs are fictional; the music is original (render_music.py).
"""
RADIO_NOTE = ("Fictional station and RJ. The English line stands in for what the RJ says on air "
              "in the station's language; keep the friendly highway-radio voice, no real station names.")
ROWS = [
    ("HUD_RADIO_TUNED", "Radio: {station}", "Toast when the player tunes the in-cab radio ({station} = station name with frequency)", "neutral", 48),
    ("HUD_RADIO_OFF", "Radio off", "Toast when the player switches the in-cab radio off", "neutral", 24),
    ("SET_ACTION_RADIO_NEXT", "Radio: next station / off", "Settings > Controls: action that cycles the in-cab radio stations, then off", "neutral", 32),
]
WORLD_ROWS = [
    ("WORLD_RADIO_STATION_SUR_SANGAM", "Sur Sangam 98.3 FM", "Fictional Hindi-language radio station (Hindustani instrumental music)", 28, RADIO_NOTE),
    ("WORLD_RADIO_STATION_SAHYADRI_LOK", "Sahyadri Lok 92.7 FM", "Fictional Marathi-language radio station (Maharashtrian folk music)", 28, RADIO_NOTE),
    ("WORLD_RADIO_STATION_DAKKHAN_EXPRESS", "Dakkhan Express 104.1 FM", "Fictional Dakhni/Urdu-language radio station (Deccan highway fusion)", 28, RADIO_NOTE),
    ("WORLD_RADIO_SUR_SANGAM_RJ_01", "RJ Meera, Sur Sangam: the road is long and so is the raga. Here is {track}.", "RJ line before a track ({track} = track title)", 90, RADIO_NOTE),
    ("WORLD_RADIO_SUR_SANGAM_RJ_02", "RJ Meera: to every driver awake at this hour, a little peace. {track}.", "RJ line before a track ({track} = track title)", 90, RADIO_NOTE),
    ("WORLD_RADIO_SUR_SANGAM_RJ_03", "Sur Sangam, music for the long haul. Next, {track}.", "RJ line before a track ({track} = track title)", 90, RADIO_NOTE),
    ("WORLD_RADIO_SAHYADRI_LOK_RJ_01", "RJ Pandu, Sahyadri Lok: drivers, keep it in low gear on the ghat. {track}!", "RJ line before a track ({track} = track title); Marathi-language station", 90, RADIO_NOTE),
    ("WORLD_RADIO_SAHYADRI_LOK_RJ_02", "From Pune to Solapur, every dhaba is tuned in. Here comes {track}.", "RJ line before a track ({track} = track title); Marathi-language station", 90, RADIO_NOTE),
    ("WORLD_RADIO_SAHYADRI_LOK_RJ_03", "RJ Pandu: dholki ready, tasha ready. {track}!", "RJ line before a track ({track} = track title); Marathi-language station", 90, RADIO_NOTE),
    ("WORLD_RADIO_DAKKHAN_EXPRESS_RJ_01", "RJ Salim, Dakkhan Express: highway on, horn ready. {track}.", "RJ line before a track ({track} = track title); Dakhni/Urdu-language station", 90, RADIO_NOTE),
    ("WORLD_RADIO_DAKKHAN_EXPRESS_RJ_02", "From Hyderabad to Solapur, the night shift is with us. {track}.", "RJ line before a track ({track} = track title); Dakhni/Urdu-language station", 90, RADIO_NOTE),
    ("WORLD_RADIO_DAKKHAN_EXPRESS_RJ_03", "Chai at the next dhaba, music right now. {track}.", "RJ line before a track ({track} = track title); Dakhni/Urdu-language station", 90, RADIO_NOTE),
    ("WORLD_RADIO_TRACK_GHAT_DAWN", "Ghat Dawn (Raag Bhupali)", "Title of an original music track (main theme)", 40, "Track titles: keep the raag name; translate the rest."),
    ("WORLD_RADIO_TRACK_BHUPALI_RAAT", "Bhupali for the Night Road", "Title of an original music track", 40, "Track titles: keep the raag name; translate the rest."),
    ("WORLD_RADIO_TRACK_DURGA_SHAM", "Durga at Dusk", "Title of an original music track (Raag Durga)", 40, "Track titles: keep the raag name; translate the rest."),
    ("WORLD_RADIO_TRACK_JATRA", "Jatra on the Highway", "Title of an original music track (village fair / jatra)", 40, ""),
    ("WORLD_RADIO_TRACK_GHAT_VARTA", "Ghat Varta", "Title of an original music track (\"news from the ghat\")", 40, ""),
    ("WORLD_RADIO_TRACK_DAKKHAN_HIGHWAY", "Dakkhan Highway", "Title of an original music track (Deccan highway)", 40, ""),
    ("WORLD_RADIO_TRACK_NIGHT_HAUL", "Night Haul", "Title of an original music track", 40, ""),
]
