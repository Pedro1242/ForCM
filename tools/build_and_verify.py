import os
import shutil
import subprocess

GODOT = r"C:\Users\Pedro\Downloads\Godot_v4.8-stable_win64_console.exe"
PROJ = r"c:\ForCM"
LOGS = []


def log(msg):
    LOGS.append(msg)
    print(msg)


def run_godot(args, label, timeout_s=240):
    p = subprocess.run([GODOT] + args, capture_output=True, text=True, timeout=timeout_s)
    out = (p.stdout or "") + "\n" + (p.stderr or "")
    errs = [l.strip() for l in out.splitlines() if "SCRIPT ERROR:" in l or "ERROR:" in l or "Parse Error:" in l]
    log(f"{label}: EXIT={p.returncode} | ERRORS={len(errs)}")
    for e in errs[:12]:
        log("  ERR: " + e)
    return p.returncode, errs, out


if os.path.exists(os.path.join(PROJ, "docs", "ROADMAP_QUEUE.md")):
    shutil.copyfile(os.path.join(PROJ, "docs", "ROADMAP_QUEUE.md"), os.path.join(PROJ, "data", "roadmap_queue.txt"))

rc_ed, err_ed, _ = run_godot(["--headless", "--path", PROJ, "--editor", "--quit"], "EDITOR")
boot_ok = True
for scene in [
    "res://scenes/main/main_menu.tscn",
    "res://scenes/main/match_bootstrap.tscn",
    "res://scenes/maps/arena_sector_01.tscn",
    "res://scenes/maps/arena_sector_02.tscn",
    "res://scenes/maps/arena_sector_03.tscn",
    "res://scenes/maps/test_arena.tscn",
]:
    rc, errs, _ = run_godot(["--headless", "--path", PROJ, "--quit-after", "5", scene], f"BOOT_{scene.split('/')[-1]}")
    if rc != 0 or errs:
        boot_ok = False

if rc_ed == 0 and not err_ed and boot_ok:
    os.makedirs(os.path.join(PROJ, "builds", "android"), exist_ok=True)
    os.makedirs(os.path.join(PROJ, "builds", "windows"), exist_ok=True)
    apk_path = os.path.join(PROJ, "builds", "android", "ProjectVanguard.apk")
    exe_path = os.path.join(PROJ, "builds", "windows", "ProjectVanguard.exe")

    run_godot(["--headless", "--path", PROJ, "--export-debug", "Android", apk_path], "EXPORT_ANDROID_APK", 240)
    if os.path.exists(apk_path):
        log(f"APK_READY: {apk_path} ({os.path.getsize(apk_path) / (1024*1024):.2f} MB)")

    run_godot(["--headless", "--path", PROJ, "--export-release", "Windows Desktop", exe_path], "EXPORT_WINDOWS_EXE", 240)
    if os.path.exists(exe_path):
        log(f"EXE_READY: {exe_path} ({os.path.getsize(exe_path) / (1024*1024):.2f} MB)")
else:
    log("SKIPPED_EXPORT_DUE_TO_VALIDATION_ERRORS")

if "set_result" in globals():
    set_result("\n".join(LOGS))
