"""Private PC walk and local verification for this checkout. No network or updates."""
import os
from pathlib import Path
import subprocess
import sys
import time
import uuid

import psutil

sys.path.insert(0, r"C:\projects\ops\branding-clock-2026-11-04")
import fair_lock

ROOT = Path(__file__).resolve().parents[1]
ENGINE = Path(r"C:\projects\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64.exe")
OUT = ROOT / ".shots" / "first-light-ii"
STOPS = {
    "1": ["--time=6.45"],
    "2": ["--cam=10,0,60,-57,5", "--time=16.5", "--zombies=0"],
    "3": ["--park", "--time=7.8", "--zombies=0"],
    "4": ["--cam=1,0,-6,0,2", "--time=22", "--zombies=0", "--flashlight"],
    "5": ["--day=16", "--time=9", "--zombies=0"],
}


def clear_pc(own=None):
    games = fair_lock.game_running()
    waiting = False
    if own is None:
        print(games, flush=True)
    # tasklist can fail inside a sandbox even when fair_lock reports set().
    if "system" not in fair_lock.running():
        raise SystemExit("Can't check running games. Nothing else will start.")
    for app in psutil.process_iter(["name"]):
        if app.pid == own:
            continue
        name = (app.info["name"] or "").lower().replace(" ", "")
        # A single headless test may start without taking the lock. It isn't
        # a game. Wait for a clear PC before claiming the lock, then monitor
        # for actual games throughout the refresh and the walk.
        if name.startswith("godot"):
            try:
                if "--headless" in app.cmdline():
                    waiting = own is None
                    continue
            except psutil.NoSuchProcess:
                continue
            except psutil.AccessDenied:
                pass
        if name.startswith(("godot", "noisefloor", "badbatch", "contentsmaybite")):
            games.add(name)
    if games:
        raise SystemExit("PC in use by " + ", ".join(sorted(games)) + ". Please try again later.")
    return not waiting


def run(env, tag, args, limit=None):
    clear_pc(os.getpid())
    log = OUT / (tag + ".log")
    print("First Light II | " + tag, flush=True)
    command = [str(ENGINE), "--path", str(ROOT), "--log-file", str(log), *args]
    started = time.monotonic()
    p = subprocess.Popen(command, cwd=ROOT, env=env)
    try:
        while p.poll() is None:
            clear_pc(p.pid)
            if limit and time.monotonic() - started > limit:
                raise SystemExit("Godot timed out. See " + str(log))
            time.sleep(0.45)
    finally:
        if p.poll() is None:
            p.kill()
            p.wait()
    if not log.is_file():
        raise SystemExit("Missing Godot log for " + tag)
    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
    errors = [line for line in lines if "ERROR:" in line or "Parse Error" in line]
    if tag == "check" and not any("ok  " in line and "test_first_light.gd" in line for line in lines):
        errors.extend([line for line in lines if line.startswith("FAIL")] or ["The requested test didn't complete."])
    if tag == "photos" and not any(line.startswith("Saved low ") for line in lines):
        errors.append("The camera pass didn't finish.")
    if p.returncode or errors:
        print("\n".join(errors[:8]))
        raise SystemExit(f"Godot stopped ({p.returncode}). See {log}")
    if tag in ("check", "photos"):
        print("\n".join(lines[-16:]))


def main(mode):
    if mode not in (*STOPS, "check", "photos"):
        raise SystemExit("Choose a stop from 1 to 5.")
    if not ENGINE.is_file() or not (ROOT / "project.godot").is_file():
        raise SystemExit("Missing Godot or the private worktree.")
    token = "Noise Floor | First Light II | " + mode + " | " + uuid.uuid4().hex
    deadline = time.monotonic() + (180 if mode in ("check", "photos") else 0)
    while True:
        if not fair_lock.LOCK.exists() and clear_pc():
            try:
                with fair_lock.LOCK.open("x", encoding="utf-8") as lock:
                    lock.write(token)
                break
            except FileExistsError:
                pass
        if time.monotonic() >= deadline:
            raise SystemExit("Another session has the PC lock or is testing. Please try again when it finishes.")
        time.sleep(1)
    try:
        profile = OUT / ("profile-" + mode)
        profile.mkdir(parents=True, exist_ok=True)
        env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile))
        run(env, "refresh", ["--headless", "--import"], 180)
        if mode == "check":
            run(env, "camera-check", ["--headless", "--check-only", "--script",
                                      "res://tools/first_light_photos.gd"], 30)
            run(env, mode, ["--headless", "--fixed-fps", "60", "--script", "res://test/run_tests.gd",
                            "--", "--only=test_first_light.gd"], 120)
        elif mode == "photos":
            run(env, mode, ["--max-fps", "30", "--audio-driver", "Dummy", "--script",
                            "res://tools/first_light_photos.gd", "--", "--no-hints", "--time=6.45",
                            "--graphics=high"], 150)
        else:
            run(env, "walk", ["--max-fps", "60", "--", "--no-hints", *STOPS[mode]])
    finally:
        if fair_lock.LOCK.exists() and fair_lock.LOCK.read_text(encoding="utf-8") == token:
            fair_lock.LOCK.unlink()


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) == 2 else "1")
