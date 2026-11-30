# Engine banks

One folder per truck id (`lp1109/`, `signa_3523/`, ...), each with an
`engine.json` manifest and its seamless `on_XXXX.ogg` / `off_XXXX.ogg` loops,
loaded by `RecordedEngineBank` from this convention path.

Since Stage 6 (E1) every roster truck has a bank here. They are **rendered,
not recorded**: `tools/audio/render_engine_banks.py` models each engine from
its `trucks.json` data (cylinders, displacement, idle, redline, growl) and
writes loops that follow the recording rules of the guide (whole engine
cycles, seamless, rpm steps at most 1.3x apart, one gain per bank). Each
folder's `SOURCE.md` says so. The procedural synth still plays the turbo, air,
road rumble and horn layers, and the engine itself for any truck without a
bank.

Re-render after changing a truck's engine data:

    python3 -m venv /tmp/audiovenv && /tmp/audiovenv/bin/pip install -r tools/audio/requirements.txt
    /tmp/audiovenv/bin/python tools/audio/render_engine_banks.py --truck all
    /tmp/audiovenv/bin/python tools/audio/render_engine_banks.py --check
    godot --headless --path game --import          # new files import with loop off
    /tmp/audiovenv/bin/python tools/audio/render_engine_banks.py --fix-imports
    godot --headless --path game --import

A field recording replaces a rendered bank file for file (same names and
manifest). How to record, cut, name, import and license a bank:
`docs/production/recorded-engine-sound-guide.md`.
