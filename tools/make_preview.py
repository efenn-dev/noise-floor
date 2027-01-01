"""Build a pinned Windows LAN preview from a clean HEAD. No updater, credentials or personal saves.

Run under the host's heavy-job guard. Requires git, Python 3.10+ and Godot 4.7.
Usage: python tools/make_preview.py path/to/Godot_v4.7-stable_win64.exe new-output-directory
"""
from pathlib import Path
import hashlib
import re
import shutil
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
GODOT = "Godot_v4.7-stable_win64.exe"
# The GLB import settings for weapons and zombies invoke this paint hook.
# Keep it available on clean installs as well as for the initial import.
CONTENT = ["project.godot", "LICENSE", "assets", "data", "scenes", "src",
           "tools/art/import_wear.gd", "tools/art/import_wear.gd.uid"]
ENTRIES = {
    "Play Noise Floor": "",
    # Lay the practice line in the open yard, clear of the house at (-5, -5).
    "Try the Railway": "-- --demo-rails --time=12 --zombies=0 --no-hints --cam=1.5,0,15.5,0,-6",
    "Try the Coal Plant": "-- --demo-coal --time=12 --no-hints",
    "Try Diversion": "res://scenes/diversion.tscn",
    "Shooting Range": "res://scenes/flight_range.tscn",
}
PROFILE = "Noise Floor Family Preview"


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def write_windows(path, text):
    path.write_text(text, encoding="utf-8", newline="\r\n")


def add_launchers(folder, revision):
    for name, args in ENTRIES.items():
        write_windows(folder / (name + ".bat"), f"""@echo off
setlocal
pushd "%~dp0" || exit /b 1
start "" /wait "godot\\{GODOT}" --path "%CD%\\game" --max-fps 60 {args}
set "result=%errorlevel%"
popd
if not "%result%"=="0" (
  echo Noise Floor could not run. Extract the whole ZIP into a new folder and try again.
  pause
)
exit /b %result%
""")
    write_windows(folder / "README.txt", f"""NOISE FLOOR   /   Family preview {revision}
Bigger map, railway and Ballistics III

PLAY TOGETHER
1. Extract this entire ZIP to a new local folder on each Windows PC.
2. Open Play Noise Floor.bat on both PCs. Compare the build codes on the title screens.
3. Choose Host a game (house network) on one PC and start a world.
4. On the same home network, choose Join a game on the other PC, enter a name
   and pick the host. If the list stays empty, type the host's local IP address.

The host keeps the world. Continue with this preview on that PC next time.
Preview saves live in %APPDATA%\\{PROFILE}. Your regular saves stay separate.
This build has no updater. Keep both players on {revision}.

QUICK SOLO PRACTICE
Try the Railway.bat     Watch the cart make a delivery. Use E at a station to reverse the line.
Try the Coal Plant.bat  A drill, a belt and a generator that keep each other going.
Try Diversion.bat       Shoot the STEEL marker with the crossbow, then walk to EXIT 02.
                        T resets the drill. Compare TIMBER or try N for night.
Shooting Range.bat      Practice bullet travel, drop and hit locations. G toggles spread.

Godot and third-party notices are in GODOT.txt and game\\assets\\CREDITS.md.
""")


def run_engine(exe, game, log, *args):
    with log.open("wb") as stream:
        result = subprocess.run([exe, "--headless", "--path", game, *args], cwd=game,
                                stdout=stream, stderr=subprocess.STDOUT, timeout=300)
    report = log.read_text(encoding="utf-8", errors="replace")
    if result.returncode or re.search(r"^ERROR:|SCRIPT ERROR|Parse Error|leaked at exit", report, re.M):
        raise RuntimeError(f"Godot failed, see {log}")
    if "Godot Engine v4.7.stable" not in report:
        raise RuntimeError(f"Check engine version in {log}")


def runtime_file(file, game):
    if not file.is_file():
        return False
    if not file.is_relative_to(game / ".godot"):
        return True
    cache = file.relative_to(game / ".godot")
    return cache.parts[0] == "imported" or cache.as_posix() in {
        ".gdignore", "global_script_class_cache.cfg", "uid_cache.bin", "extension_list.cfg",
    }


def build(engine, out):
    if engine.name != GODOT or not engine.is_file():
        raise SystemExit(f"Expected {GODOT}")
    if git("status", "--porcelain"):
        raise SystemExit("Commit the candidate before packaging it.")
    commit = git("rev-parse", "HEAD")
    pin = commit[:9]
    folder = out / ("NoiseFloor-" + pin)
    stage = out / "staging" / folder.name
    game = stage / "game"
    if out.parent == ROOT / "build":
        out.parent.mkdir(exist_ok=True)
        (out.parent / ".gdignore").touch()
    out.mkdir(parents=True)
    game.mkdir(parents=True)
    (stage / "godot").mkdir()
    exe = stage / "godot" / GODOT
    shutil.copyfile(engine, exe)
    src = out / "source.zip"
    git("archive", "--format=zip", "-0", "--output=" + str(src), commit, "--", *CONTENT)
    with zipfile.ZipFile(src) as source:
        source.extractall(game)
    (game / "version.txt").write_text(pin + "  Family preview - Bigger map, railway and Ballistics III\n", encoding="utf-8")
    (game / "override.cfg").write_text(
        '[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="' + PROFILE + '"\n',
        encoding="utf-8")
    add_launchers(stage, pin)
    print("Importing", commit, flush=True)
    run_engine(exe, game, out / "import.log", "--import")
    if not (game / ".godot/global_script_class_cache.cfg").is_file():
        raise RuntimeError("Godot did not import the game")
    notices = out / "notices.gd"
    notices.write_text("""extends SceneTree
func _initialize() -> void:
    var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
    if f == null:
        quit(1)
        return
    f.store_line(Engine.get_license_text())
    f.store_line(JSON.stringify(Engine.get_copyright_info(), "  "))
    var licenses := Engine.get_license_info()
    for name: String in licenses:
        f.store_line(name)
        f.store_line(licenses[name])
    f.close()
    quit()
""", encoding="utf-8")
    run_engine(exe, game, out / "notices.log", "--script", notices, "--", stage / "GODOT.txt")
    if not (stage / "GODOT.txt").is_file():
        raise RuntimeError("Missing engine notices")
    archive = out / ("NoiseFloor-Family-" + pin + ".zip")
    print("Packing", archive.name, flush=True)
    with zipfile.ZipFile(archive, "x", zipfile.ZIP_DEFLATED, compresslevel=3) as dest:
        for path in sorted(stage.rglob("*")):
            if runtime_file(path, game):
                dest.write(path, path.relative_to(stage.parent))
    with zipfile.ZipFile(archive) as bundle:
        bundle.extractall(out)  # verify every entry's CRC and leave an exact playable copy
    digest = hashlib.sha256()
    with archive.open("rb") as file:
        for chunk in iter(lambda: file.read(1024 * 1024), b""):
            digest.update(chunk)
    archive.with_suffix(".zip.sha256").write_text(digest.hexdigest() + "  " + archive.name + "\n", encoding="ascii")
    print(archive, archive.stat().st_size, digest.hexdigest())


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    build(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve())
