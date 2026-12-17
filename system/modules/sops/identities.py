"""Create guest identities and derive exact SOPS rules for deployed secrets."""
import argparse
from collections import defaultdict
import difflib
from pathlib import Path
import re

import yaml

from offline import decrypt, encrypt, manifest, run, updatekeys, write


START = "  # BEGIN managed workload keys\n"
END = "  # END managed workload keys\n"


def public_key(private):
    return run("age-keygen", "-y", data=private).decode().strip()


def pattern(path):
    return "^" + re.escape(str(path)) + "$"


def update(instances, *, apply=False, check=False, verify_private=False, rotate=None):
    policy = Path(".sops.yaml")
    current = policy.read_text()
    base = re.sub(START + ".*?" + END, "", current, flags=re.S)
    rules = yaml.safe_load(base)["creation_rules"]

    def recipients(path):
        rule = next(r for r in rules if re.search(r.get("path_regex", ""), path))
        return rule["key_groups"][0]

    admin = recipients("signer.admin")
    owners = defaultdict(set)
    tls_keys = {f"system/modules/ca/_generated/{domain}.key"
                for instance in instances for domain in instance["domains"]}
    managed = set(tls_keys)
    guest_keys = set()
    rotated = {}
    changed = False
    for instance in instances:
        node, guest, paths = (instance[k] for k in ("node", "container", "secrets"))
        if not paths and not instance["needsIdentity"]:
            continue
        path = Path(instance["dir"])
        if guest:
            key = path / f"{guest}.age"
            pub = path / f"{guest}.age.pub"
            rotating = rotate == f"{node}/{guest}"
            if not rotating and key.exists() != pub.exists():
                raise SystemExit(f"{node}/{guest}: incomplete Age key pair, restore it or use --rotate")
            if rotating or not key.exists():
                if check:
                    raise SystemExit(f"{node}/{guest}: missing Age identity")
                private = run("age-keygen")
                recipient = public_key(private)
                pair = {key: encrypt(key, private), pub: (recipient + "\n").encode()}
                if rotating:
                    rotated = pair
                else:
                    for file, data in pair.items():
                        changed |= write(file, data)
            else:
                recipient = pub.read_text().strip()
                if verify_private and public_key(decrypt(key)) != recipient:
                    raise SystemExit(f"{node}/{guest}: private and public keys disagree")
                guest_keys.add(key)
            identities = [recipient]
            managed.update(paths)
        else:
            identities = recipients(str(path / "cryonet.key"))["age"]
        for secret in paths:
            owners[secret].update(identities)

    if rotate and not rotated:
        raise SystemExit("rotation requires a deployed HOST/CONTAINER with secrets")

    # Keep exact rules for surviving files after the last consumer leaves.
    # An empty owner set grants only the administrators, never the catch-all rule.
    if START in current:
        previous = yaml.safe_load(current.split(START, 1)[1].split(END, 1)[0]) or []
        patterns = {r["path_regex"] for r in previous}
        managed.update(str(p) for p in Path("system/modules").rglob("*")
                       if pattern(p) in patterns and p.is_file())

    generated = []
    for secret in sorted(managed):
        group = dict(admin, age=sorted(set(admin.get("age", [])) | owners[secret]))
        generated.append(dict(path_regex=pattern(secret), key_groups=[group]))

    proposed = base
    if generated:
        block = yaml.safe_dump(generated, sort_keys=False, width=120)
        block = START + "".join("  " + line for line in block.splitlines(True)) + END
        proposed = base.replace("creation_rules:\n", "creation_rules:\n" + block, 1)
    if proposed != current:
        print("".join(difflib.unified_diff(current.splitlines(True), proposed.splitlines(True),
                                           ".sops.yaml", "proposed .sops.yaml")))
        if check:
            raise SystemExit("SOPS workload rules need updating")
        if apply:
            changed |= write(policy, proposed.encode())
    if apply or check:
        for path in sorted(guest_keys | {Path(s) for s in managed}):
            if not path.is_file():
                if str(path) in tls_keys:
                    continue  # A new TLS key is issued after its SOPS rule exists.
                raise SystemExit(f"Missing workload secret: {path}")
            changed |= updatekeys(path, check=check)
        for path, data in rotated.items():
            changed |= write(path, data)
    return changed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--apply", action="store_true",
                      help="write the reviewed rules and update existing recipients")
    mode.add_argument("--check", action="store_true", help="check identities and recipients without writing")
    parser.add_argument("--verify-private", action="store_true")
    parser.add_argument("--rotate", metavar="HOST/CONTAINER",
                        help="rotate a guest identity together with its business file grants")
    args = parser.parse_args()
    if args.rotate and not args.apply:
        parser.error("rotation requires --apply")
    update(manifest("instances"), **vars(args))


if __name__ == "__main__":
    main()
