"""Synchronize the credentials described by one evaluation of mesh-credentials."""
import argparse
from pathlib import Path

import cryonet
import identities
import internal_tls
from offline import manifest, updatekeys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="report stale files without writing")
    mode.add_argument("--hook", action="store_true", help="stop the commit if files changed")
    parser.add_argument("--verify-private", action="store_true", help="decrypt and compare key pairs")
    args = parser.parse_args()
    inventory = manifest()
    instances = inventory["instances"]
    network = inventory["cryonet"]
    options = dict(check=args.check, verify_private=args.verify_private)

    changed = identities.update(instances, apply=not args.check, **options)
    keys = [Path(node["dir"]) / "cryonet.key" for node in network["nodes"].values()]
    keys.extend([Path("system/modules/ca/root-ca.key.admin"),
                 Path("system/modules/cryonet/_generated/ca.key.admin")])
    for key in keys:
        if key.is_file():
            changed |= updatekeys(key, check=args.check)
    changed |= internal_tls.update(instances, **options)
    changed |= cryonet.update(network, **options)
    if args.hook and changed:
        raise SystemExit("Review and stage the updated credentials before committing again.")


if __name__ == "__main__":
    main()
