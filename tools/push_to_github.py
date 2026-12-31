import os
import shutil
import stat
import subprocess

ROOT = r"c:\ForCM"
REMOTE = "https://github.com/Pedro1242/ForCM.git"
LOGS = []


def on_rm_error(func, path, exc_info):
    os.chmod(path, stat.S_IWRITE)
    func(path)


def run(args, check=False):
    p = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, timeout=180)
    out = ((p.stdout or "") + "\n" + (p.stderr or "")).strip()
    LOGS.append(f"$ {' '.join(args)} -> RC={p.returncode}")
    if out:
        for line in out.splitlines()[:20]:
            LOGS.append("  " + line)
    if check and p.returncode != 0:
        raise RuntimeError(f"Command failed: {args}")
    return p.returncode, out


try:
    git_dir = os.path.join(ROOT, ".git")
    # Check if local repo is sha1 instead of sha256
    if os.path.isdir(git_dir):
        rc_fmt, out_fmt = run(["git", "rev-parse", "--show-object-format"])
        if "sha256" not in out_fmt:
            shutil.rmtree(git_dir, onerror=on_rm_error)

    if not os.path.isdir(git_dir):
        run(["git", "init", "--object-format=sha256", "-b", "main"], check=True)
        run(["git", "remote", "add", "origin", REMOTE], check=True)
    else:
        run(["git", "remote", "set-url", "origin", REMOTE], check=True)

    run(["git", "fetch", "origin", "main"], check=True)
    run(["git", "reset", "--soft", "origin/main"])
    run(["git", "add", "-A"], check=True)

    # Safety check: verify zero staged files > 90 MB (GitHub hard limit is 100 MB)
    p_ls = subprocess.run(["git", "ls-files"], cwd=ROOT, capture_output=True, text=True)
    oversized = []
    for rel in (p_ls.stdout or "").splitlines():
        full = os.path.join(ROOT, rel)
        if os.path.isfile(full):
            sz = os.path.getsize(full)
            if sz > 90 * 1024 * 1024:
                oversized.append(f"{rel} ({sz / (1024*1024):.1f} MB)")
    LOGS.append(f"STAGED_FILES_COUNT={len((p_ls.stdout or '').splitlines())} | OVERSIZED={len(oversized)}")
    if oversized:
        raise RuntimeError("Oversized files detected: " + ", ".join(oversized))

    rc_diff, _ = run(["git", "diff", "--cached", "--quiet"])
    if rc_diff != 0:
        run(["git", "commit", "-m", "v1.1.0: Project Vanguard Zero Protocol + GitHub Pages site"], check=True)

    rc_push, _ = run(["git", "push", "-u", "origin", "main"])
    LOGS.append(f"PUSH_STATUS={'OK' if rc_push == 0 else 'FAILED'}")
except Exception as e:
    LOGS.append(f"ERROR: {e}")

result_text = "\n".join(LOGS)
if "set_result" in globals():
    set_result(result_text)
else:
    print(result_text)
