# How to get LONG HAUL from GitHub and play it on your PC

This guide goes from "the code is on GitHub" to "I am driving a truck", step by step. It covers **five routes**. Pick the first one that suits you:

| Route | You need | Time | Best for |
|---|---|---|---|
| **A. Download a release zip** | A web browser | 5 min | Just playing; sharing with friends and testers |
| **B. Download the CI build (artifact)** | A GitHub login with access to the repository | 5 min | Playing the newest `main` build without making a release |
| **C. Run from source in the Godot editor** | Godot 4.7.2 (free, about 60 MB) | 15–30 min the first time | Development, trying a branch, debugging |
| **D. Export your own .exe on your PC** | Godot 4.7.2 plus its export templates | 30 min | An offline build you made yourself |
| **E. Command line, no editor window** | Godot 4.7.2 and a terminal | 10 min | Scripted runs, the benchmark, tests |

> **The game:** Windows 10/11 64-bit or Linux x86_64. It uses the Forward+ renderer, so the graphics card needs **Vulkan** (most GPUs from 2016 on, including Intel UHD/Iris iGPUs with current drivers). The download is small, about 60–90 MB for each platform.
>
> **Godot version:** always use **Godot 4.7.2-stable, standard edition** (not the ".NET"/C# edition). Other versions may re-import or break the project; the CI tests 4.7.2 only.

---

## Route A: Download a release zip (easiest)

### A1. Make a release (once per version; the project owner does this)

The `exports` workflow (`.github/workflows/exports.yml`) builds both platforms, runs the game's release smoke test on Linux and on a real Windows machine, and only then attaches the zips to a GitHub Release. You can start it in either of two ways:

**From the GitHub website (no tools needed):**

1. Open `https://github.com/lord007bit/LONG-HAUL`.
2. On the right, click **Releases**, then **Draft a new release**.
3. Click **Choose a tag**, type a new version tag such as `v0.7.0`, and choose **Create new tag: v0.7.0 on publish**. The target branch is `main`.
4. Give it a title (for example `LONG HAUL v0.7.0`) and click **Publish release**.
5. Open the **Actions** tab. An **exports** run for `v0.7.0` appears. It takes about 30–45 minutes: export, then Linux smoke, then 5 Windows smokes, then **release**.
6. When it is green, the release has three files attached: `LongHaul-v0.7.0-windows.zip`, `LongHaul-v0.7.0-linux.zip` and `SHA256SUMS.txt`.

**From a terminal:**

```bash
git checkout main && git pull
git tag v0.7.0
git push origin v0.7.0
```

The same workflow runs and creates the release by itself.

> The tag must start with `v`. If a smoke test fails, no files are attached. Fix the problem, delete the tag and release, and tag again.

### A2. Download and play on Windows

1. Open the repository's **Releases** page and expand **Assets** under the newest release.
2. Click **`LongHaul-v0.7.0-windows.zip`** to download it.
3. In Explorer, right-click the zip → **Extract All…** → choose a folder you own, such as `D:\Games\LongHaul`.
   - Do **not** run it from inside the zip, and avoid `C:\Program Files` (it is write-protected).
4. Open the extracted `LongHaul-windows` folder. It holds three files that must stay together:
   - `LongHaul.exe`: the game;
   - `LongHaul.pck`: all game data (the exe will not start without it);
   - `LongHaul.console.exe`: the same game with a log window, for troubleshooting.
5. Double-click **`LongHaul.exe`**.
6. **Windows SmartScreen** may say "Windows protected your PC", because the exe is not code-signed. Click **More info → Run anyway**. You only need to do this once.
7. Optional: right-click `LongHaul.exe` → **Show more options → Send to → Desktop (create shortcut)**.

### A3. Download and play on Linux

```bash
cd ~/Downloads
unzip LongHaul-v0.7.0-linux.zip -d ~/Games
cd ~/Games/LongHaul-linux
chmod +x long-haul.x86_64        # needed if your unzip tool dropped the flag
./long-haul.x86_64
```

`long-haul.pck` must stay next to the binary. You can also double-click the binary in a file manager, if your desktop allows running executables.

**Check the download (optional):** `sha256sum -c SHA256SUMS.txt --ignore-missing` on Linux, or `Get-FileHash LongHaul-v0.7.0-windows.zip` in PowerShell, compared against `SHA256SUMS.txt`.

---

## Route B: Download the CI build (artifact)

Every push to `main` (and to `arena/**` branches) builds both platforms. You can download those builds without making a release.

1. Sign in to GitHub. Artifacts are only visible to signed-in users with access to the repository.
2. Open the repository → **Actions** tab → choose **exports** in the left list.
3. Click the newest run with a **green tick** on branch `main`.
4. Scroll to **Artifacts** at the bottom of the run page:
   - **`long-haul-windows`**: Windows build;
   - **`long-haul-linux`**: Linux build.
5. Click one to download a zip, then follow **A2** or **A3** from step 3.
   - The Windows artifact unpacks straight into `LongHaul.exe`, `LongHaul.pck` and `LongHaul.console.exe`, without a subfolder.
   - On Linux, **always** run `chmod +x long-haul.x86_64`, because artifact zips do not keep the executable flag.

> Artifacts are deleted after **90 days**. For something permanent, use route A.

---

## Route C: Run from source in the Godot editor

### C1. Get the code

Pick **one** way:

- **ZIP (no Git):** on the repository page, click the green **Code** button → **Download ZIP**, and extract it, for example to `D:\Dev\LONG-HAUL`. To get a branch other than `main`, switch the branch selector first.
- **Git:**
  ```bash
  git clone https://github.com/lord007bit/LONG-HAUL.git
  cd LONG-HAUL
  git checkout main          # or any branch, e.g. arena/930926a0-long-haul
  ```
- **GitHub Desktop:** **File → Clone repository → URL** → `lord007bit/LONG-HAUL`.
- **GitHub CLI:** `gh repo clone lord007bit/LONG-HAUL`.

There is no Git LFS in this repository. Models (`.glb`), fonts and audio are normal files, so the ZIP and the clone are complete.

### C2. Install Godot 4.7.2

1. Open `https://godotengine.org/download/archive/` and choose **4.7.2-stable**.
2. Download **Godot Engine – Standard** for your OS:
   - Windows: `Godot_v4.7.2-stable_win64.exe.zip`;
   - Linux: `Godot_v4.7.2-stable_linux.x86_64.zip`.
3. Unzip it. Godot is a single program and needs no installer. On Linux, run `chmod +x Godot_v4.7.2-stable_linux.x86_64`.
4. Other ways to install it:
   - **Steam:** "Godot Engine". Make sure the beta/branch is 4.7.2.
   - **Scoop** (Windows): `scoop bucket add extras`, then `scoop install godot@4.7.2` if that version is listed.
   - **Flatpak** (Linux): `org.godotengine.Godot`. It only follows the newest version, so check that it shows 4.7.2.

### C3. Open the project

1. Start Godot. The **Project Manager** opens.
2. Click **Import**, browse to the repository's **`game/project.godot`** file (inside the `game` folder, not the repository root), and click **Import & Edit**.
3. **The first import takes several minutes.** Godot converts every model, texture and font, and the progress bar may pause on big files. Wait until it finishes.
   - You may see a few yellow warnings in the Output panel during the first import. If the first run shows "Cannot open file … .translation", close Godot and open the project again (it is a one-time import race).
4. Press **F5** (or the ▶ **Run Project** button at the top right). The game starts at the title screen in its own window.
   - **F6** runs only the scene you have open, so use **F5** to play the game.
5. To stop, close the game window or press **F8** in the editor.

---

## Route D: Export your own .exe on your PC

You need route C working first.

### D1. Install the export templates (once)

- **Inside the editor:** **Editor → Manage Export Templates… → Download and Install**. Godot fetches the 4.7.2 templates, about 1 GB.
- **Offline:** download `Godot_v4.7.2-stable_export_templates.tpz` from the same archive page, then **Editor → Manage Export Templates… → Install from File**.

### D2. Export

1. **Project → Export…**. Two presets already exist: **Windows** and **Linux**. Their settings come from `game/export_presets.cfg`; do not change the filters.
2. Select **Windows**, click **Export Project…**, **untick "Export With Debug"**, and keep the suggested path `build/export/windows/LongHaul.exe` (outside `game/`).
3. Click **Save**. You get `LongHaul.exe`, `LongHaul.pck` and `LongHaul.console.exe`. Copy all three together.
4. Repeat for **Linux** if you want it. You can export Windows builds from Linux and Linux builds from Windows.

**Command line equivalent** (from the repository root):

```bash
godot --headless --path game --import
godot --headless --path game --export-release "Windows" ../build/export/windows/LongHaul.exe
godot --headless --path game --export-release "Linux"   ../build/export/linux/long-haul.x86_64
```

The output folder `build/` is ignored by Git, so nothing gets committed by mistake.

---

## Route E: Command line, no editor window

```bash
# Play the game straight from source (opens the game window, not the editor):
godot --path game

# Run the full automated gate (tests, lints, asset checks). This takes about 25 minutes on 2 cores:
GODOT=/path/to/godot bash tools/test.sh

# Check an exported build headlessly: career, world, save, exit, Continue.
./long-haul.x86_64 --headless -- --release-smoke          # Linux
LongHaul.console.exe --headless -- --release-smoke        # Windows (prints RELEASE_SMOKE OK)
```

On Windows, `godot` means the full path of the Godot `.exe` you unzipped, such as `D:\Tools\Godot_v4.7.2-stable_win64.exe`.

---

## First launch: what to do in the game

1. **Title screen:** choose **New Career**. **Continue** appears after your first save.
2. **Language:** **Settings → General → Language**: English or हिन्दी. The change applies at once.
3. **Graphics:** **Settings → Graphics**. Presets are **Low / Medium / High / Ultra**.
   - Start with **Medium** on an integrated GPU, and **High** on a GTX 1660-class card.
   - Press **F3** in game for the fps overlay.
4. The story opens in Marathwada at dawn: your father Datta hands you the keys to his truck, and the first load (*Pehla Load*) is also the driving tutorial. After that, take jobs from the job board (**J**), drive them, and deliver. Free roam is always open.

### Default controls (keyboard / gamepad)

| Action | Key | Gamepad |
|---|---|---|
| Accelerate / brake | W / S | Right / left trigger |
| Steer | A / D | Left stick |
| Gear up / down | E / Q | RB / LB |
| Clutch | Left Shift | |
| Handbrake (hold) | Space | A |
| Parking brake | P | D-pad down |
| Retarder − / + | , / . | D-pad left / right |
| Horn | H | Left stick click |
| Camera (chase / cab / far chase / yard top) | C | Y |
| Look around | Mouse (or hold right mouse button, see **Settings → Controls**); numpad 4 / 6 / 8 / 2 | Right stick |
| Indicators (left / right, self-cancelling) | [ / ] | |
| Hazard lights | 0 | |
| Headlight mode (Auto / dipped / high beam / off) | B | |
| Wipers (Auto / on / off) | X | |
| Cruise control (latch ≥ 18 km/h, brake cancels) | = | |
| Engine on/off | I | |
| Couple trailer | T | D-pad up |
| Diff lock / lift axle | L / U | |
| Reset truck to road | R | Back |
| Map | M | X |
| Jobs / Garage / Skills / Profile / Journal | J / G / K / O / N | |
| Rest at a stop | Z | |
| Roadside fix | F | |
| Next radio station | V | |
| Controls help overlay | F1 | |
| Pause menu (save, settings, quit) | Esc | Start |
| Photo mode / take photo | F2 / Enter | |
| Performance overlay | F3 | |
| Dismiss the newest notification | Delete | |

**Free look:** by default the mouse always looks around while you drive, and the cursor is hidden. The cursor comes back in the pause menu (Esc), on the map and on every screen. The view eases back to the road about 1.5 s after you stop looking while the truck is moving. **Settings → Controls** offers "Hold right button" instead, plus look sensitivity and invert vertical look.

**F3 overlay:** fps, average and worst frame time over the last second, GPU and CPU render time, the slowest physics step and physics steps per frame, streaming and traffic cost (open world), draw calls, objects, video memory. Memory is shown in debug builds only. The physics-model and surface rows of the driving HUD appear only while F3 is on.

**Settings → Controls** lets you rebind any key: click an action, then press the new key. **Settings → Accessibility** has the one-handed **Keyboard layout** (left hand only, or right hand only with the arrow keys), tap-toggle handbrake and clutch, high contrast, reduced camera motion, and menus read aloud.

### Where your files are

The game keeps everything in one user folder:

| OS | Folder |
|---|---|
| Windows | `%APPDATA%\Godot\app_userdata\LONG HAUL — Trucking Empire\` (paste it into the Explorer address bar) |
| Linux | `~/.local/share/godot/app_userdata/LONG HAUL — Trucking Empire/` |

Inside it:

- `saves/`: career saves. **Back up this folder** before trying a new build; older saves migrate forward automatically.
- `settings.cfg`: settings and key bindings. Delete it to reset everything.
- `photos/`: photo-mode pictures.
- `bench/`: benchmark reports.

Runs from the editor (route C) and from exported builds (routes A, B, D) share this folder, so the same saves show up in both.

---

## Measuring performance (your D-4 benchmark)

This drives the Pune → Solapur route automatically (dusk to night, light rain, heavy traffic) and writes a report.

```text
Windows:  LongHaul.console.exe --resolution 1920x1080 --disable-vsync -- --bench-route --bench-tier=medium
Linux:    ./long-haul.x86_64 --resolution 1920x1080 --disable-vsync -- --bench-route --bench-tier=high
From source: GODOT=/path/to/godot bash tools/bench_route.sh high
```

- Use tier `low` or `medium` on the **Minimum** machine (target: 30 fps average, 1 % low ≥ 24).
- Use tier `high` on the **Recommended** machine (target: 60 fps average, 1 % low ≥ 45).
- The last console line, `BENCH_ROUTE report=…`, shows where the JSON report is (in `bench/` in the folder above). Send that file and it goes into the Stage 7 report (§4).

---

## Troubleshooting

| Problem | Fix |
|---|---|
| "Windows protected your PC" | **More info → Run anyway** (the game is unsigned). |
| The antivirus quarantines `LongHaul.exe` | False positives on unsigned Godot games are common. Restore the file, and add the game folder as an exclusion. |
| Error: "Couldn't load project data" or "pck not found" | `LongHaul.pck` / `long-haul.pck` is missing, renamed or in another folder. Keep it next to the exe, with the same base name. |
| "Your video card driver does not support Vulkan" or a black window | Update the GPU driver (Intel/AMD/NVIDIA website). As a last resort, start with `--rendering-driver opengl3`, for example by adding it after the exe path in a shortcut's **Target**. It looks simpler but runs. |
| On a laptop, the game uses the weak GPU | Windows **Settings → Display → Graphics** → add `LongHaul.exe` → **High performance**. |
| Linux: "Permission denied" | `chmod +x long-haul.x86_64` |
| Linux: no sound | The game uses PulseAudio or PipeWire-Pulse. Check `pactl info`. |
| Low fps | Use a lower preset in **Settings → Graphics**, and press F3 to check. |
| It crashed, and you want to report it | Run `LongHaul.console.exe` (Windows) or the Linux binary from a terminal, reproduce the crash, and copy the text in the window. Also attach `logs/godot.log` from the user folder. |
| Editor: "This project was made with a different Godot version" | You opened it with a version other than 4.7.2. Close it **without saving** and use 4.7.2. |
| Editor: lots of red script errors after a `git pull` | Close the editor, delete `game/.godot/` (the import cache), and reopen. It re-imports everything. |
| Hindi text shows boxes | You are on a build from before Stage L. Download a newer one. |

## Uninstalling

Delete the game folder. To remove saves and settings too, delete the user folder listed in **Where your files are**.
