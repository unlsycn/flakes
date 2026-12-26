import json
import os
import re
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile


def fields(path):
    result = {}
    for line in path.read_text().splitlines():
        parts = line.split(maxsplit=1)
        if len(parts) == 2 and not parts[0].startswith("#"):
            result[parts[0]] = parts[1]
    return result


def install(system, esp, boot, name):
    spec = json.loads((system / "boot.json").read_text())
    guest = spec["org.nixos.specialisation.v1"]["hyperv"]
    entries = boot / "loader/entries"
    default = fields(esp / "loader/loader.conf")["default"]
    native = fields(entries / default)
    if f'init={spec["org.nixos.bootspec.v1"]["init"]}' not in native["options"].split():
        raise SystemExit("Native boot entry does not match the requested system")

    # Several generations can share the same specialisation.
    init = f'init={guest["org.nixos.bootspec.v1"]["init"]}'
    matches = []
    for path in entries.glob("nixos-*.conf"):
        entry = fields(path)
        if entry.get("version") != native["version"]:
            continue
        if init in entry.get("options", "").split():
            matches.append(path)
    if len(matches) != 1:
        raise SystemExit(f"Expected one Hyper-V entry for {init}, found {len(matches)}")

    content = re.sub(
        r"^title[ \t]+.*$", "title Hyperion (Hyper-V)", matches[0].read_text(), flags=re.M
    )
    with NamedTemporaryFile(mode="w", dir=entries, delete_on_close=False) as tmp:
        tmp.write(content)
        tmp.flush()
        os.fsync(tmp.fileno())
        os.replace(tmp.name, entries / name)


if __name__ == "__main__":
    install(Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4])
