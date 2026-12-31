import os
import shutil
import subprocess

ROOT = r"c:\ForCM"
info = []
for tool in ("git", "gh"):
    path = shutil.which(tool)
    info.append(f"{tool}={path}")
info.append(f"has_git_dir={os.path.isdir(os.path.join(ROOT, '.git'))}")
info.append(f"has_gitignore={os.path.isfile(os.path.join(ROOT, '.gitignore'))}")
info.append(f"has_readme={os.path.isfile(os.path.join(ROOT, 'README.md'))}")
if shutil.which("git"):
    for cmd in (["git", "config", "--global", "user.name"], ["git", "config", "--global", "user.email"]):
        p = subprocess.run(cmd, capture_output=True, text=True)
        info.append(f"{cmd[-1]}={(p.stdout or '').strip()}")
if shutil.which("gh"):
    p = subprocess.run(["gh", "auth", "status"], capture_output=True, text=True)
    info.append(f"gh_auth_rc={p.returncode}")

out = "\n".join(info)
if "set_result" in globals():
    set_result(out)
else:
    print(out)
