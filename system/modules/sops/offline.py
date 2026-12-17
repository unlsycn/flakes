"""Shared I/O for the offline identity tools. Run from the flake root."""
import json
import os
from pathlib import Path
import subprocess
import tempfile


def run(*args, data=None):
    return subprocess.run(args, input=data, stdout=subprocess.PIPE, check=True).stdout


def manifest(field=None):
    target = ".#mesh-credentials" + (f".{field}" if field else "")
    return json.loads(run("nix", "eval", "--json", "--no-write-lock-file", target))


def updatekeys(path, *, check):
    """Let SOPS compare the public recipients before it requests a data key."""
    # In check mode a proposed change reaches the confirmation prompt with no input.
    flag = "--enable-local-keyservice=false" if check else "--yes"
    before = path.read_bytes()
    result = subprocess.run(["sops", "updatekeys", flag, path], stdin=subprocess.DEVNULL,
                            capture_output=True, text=True)
    if result.returncode:
        if check and result.stdout:
            raise SystemExit(f"{path}: SOPS recipients need updating\n{result.stdout.strip()}")
        raise SystemExit(f"{path}: cannot synchronize recipients\n{result.stderr.strip()}")
    if path.read_bytes() == before:
        return False
    print(f"updated recipients for {path}")
    return True


def decrypt(path):
    return run("sops", "decrypt", "--input-type", "binary", "--output-type", "binary", path)


def encrypt(path, data):
    return run("sops", "encrypt", "--filename-override", path,
               "--input-type", "binary", "--output-type", "binary", data=data)


def write(path, data):
    if path.exists() and path.read_bytes() == data:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        f.write(data)
    os.replace(f.name, path)
    print(f"updated {path}")
    return True


def scratch():
    return tempfile.TemporaryDirectory(dir="/dev/shm" if Path("/dev/shm").is_dir() else None)
