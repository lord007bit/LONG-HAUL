"""Stage 8 E1 (item-e-audit P7, G3, G5): the F3 performance overlay rows,
free-look settings and the look / dismiss-notification actions.

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage8_e1.py
    python3 tools/loc/hindi.py apply tools/loc/rows/stage8_e1.py

HINDI STATUS: DRAFT, PENDING THE OWNER'S REVIEW (2026-12-01). The HI cells
below are first drafts written to the glossary and style guide; the owner
reviews them in the E1 pull request. Apply the owner's edits exactly as
given, then remove this notice.

PERF_FRAME_MS and PERF_PHYSICS_MS were retired with this batch (the overlay
now shows average / worst frame time from its own one-second window and the
slowest physics step plus steps per frame).
"""
PERF = "Performance overlay row (developer, F3)"
ROWS = [
    ("PERF_FRAME_AVG_MS", "Frame avg (ms)", PERF, "neutral", 20,
     "Average frame time over the last second, in milliseconds."),
    ("PERF_FRAME_WORST_MS", "Frame worst (ms)", PERF, "neutral", 20,
     "Slowest single frame in the last second, in milliseconds."),
    ("PERF_GPU_MS", "GPU time (ms)", PERF, "neutral", 20,
     "Time the graphics card spent drawing the last frame."),
    ("PERF_CPU_RENDER_MS", "CPU render (ms)", PERF, "neutral", 20,
     "Time the processor spent preparing the last frame for drawing."),
    ("PERF_PHYSICS_STEP_MS", "Physics step (ms)", PERF, "neutral", 20,
     "Slowest single physics step in the last second."),
    ("PERF_PHYSICS_STEPS", "Physics steps/frame", PERF, "neutral", 20,
     "How many physics steps run per drawn frame on average."),
    ("PERF_STREAM_MS", "Streaming max (ms)", PERF, "neutral", 20,
     "Slowest per-frame cost of loading world tiles in the last second."),
    ("PERF_TRAFFIC_MS", "Traffic max (ms)", PERF, "neutral", 20,
     "Slowest per-frame cost of the traffic simulation in the last second."),
    ("SET_LOOK_MODE", "Mouse look", "Settings > Controls: dropdown label (how the mouse turns the camera)", "neutral", 32),
    ("SET_LOOK_MODE_ALWAYS", "Always on", "Settings > Controls: mouse look option", "neutral", 24,
     "Every mouse movement looks around; the cursor is hidden while driving and comes back in menus."),
    ("SET_LOOK_MODE_HOLD", "Hold right button", "Settings > Controls: mouse look option", "neutral", 24,
     "The mouse looks around only while the right button is held; letting go returns the view."),
    ("SET_LOOK_SENSITIVITY", "Look sensitivity", "Settings > Controls: slider label (mouse look speed)", "neutral", 32),
    ("SET_LOOK_INVERT_Y", "Invert vertical look", "Settings > Controls: on/off (moving the mouse up looks down)", "neutral", 40),
    ("SET_LOOK_NOTE", "Look around with the mouse, the look keys or the right stick. While you drive, the view returns to the road by itself.",
     "Settings > Controls: explanatory caption under the look settings", "friendly", 140),
    ("SET_ACTION_LOOK_LEFT", "Look left", "Settings > Controls: action name in key rebinding", "neutral", 32),
    ("SET_ACTION_LOOK_RIGHT", "Look right", "Settings > Controls: action name in key rebinding", "neutral", 32),
    ("SET_ACTION_LOOK_UP", "Look up", "Settings > Controls: action name in key rebinding", "neutral", 32),
    ("SET_ACTION_LOOK_DOWN", "Look down", "Settings > Controls: action name in key rebinding", "neutral", 32),
    ("SET_ACTION_DISMISS_TOAST", "Dismiss notification", "Settings > Controls: action name (closes the newest notification)", "neutral", 32),
]

HI = {
    "PERF_FRAME_AVG_MS": "फ़्रेम औसत (मिसे)",
    "PERF_FRAME_WORST_MS": "फ़्रेम अधिकतम (मिसे)",
    "PERF_GPU_MS": "जीपीयू समय (मिसे)",
    "PERF_CPU_RENDER_MS": "सीपीयू रेंडर (मिसे)",
    "PERF_PHYSICS_STEP_MS": "फ़िज़िक्स स्टेप (मिसे)",
    "PERF_PHYSICS_STEPS": "फ़िज़िक्स स्टेप/फ़्रेम",
    "PERF_STREAM_MS": "स्ट्रीमिंग अधिकतम (मिसे)",
    "PERF_TRAFFIC_MS": "ट्रैफ़िक अधिकतम (मिसे)",
    "SET_LOOK_MODE": "माउस से देखना",
    "SET_LOOK_MODE_ALWAYS": "हमेशा चालू",
    "SET_LOOK_MODE_HOLD": "दायाँ बटन दबाए रखें",
    "SET_LOOK_SENSITIVITY": "देखने की संवेदनशीलता",
    "SET_LOOK_INVERT_Y": "ऊपर-नीचे देखना उलटें",
    "SET_LOOK_NOTE": "माउस, देखने की कुंजियों या दाएँ स्टिक से चारों ओर देखें। ड्राइव करते समय नज़र अपने-आप सड़क पर लौट आती है।",
    "SET_ACTION_LOOK_LEFT": "बाएँ देखें",
    "SET_ACTION_LOOK_RIGHT": "दाएँ देखें",
    "SET_ACTION_LOOK_UP": "ऊपर देखें",
    "SET_ACTION_LOOK_DOWN": "नीचे देखें",
    "SET_ACTION_DISMISS_TOAST": "सूचना हटाएँ",
}
