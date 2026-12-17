"""Sign the node inventory without changing keys during ordinary renewals."""
import argparse
import base64
import json
from pathlib import Path
import subprocess
import time

from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey
from offline import decrypt, encrypt, manifest, run, scratch, write


def cert(*args):
    return run("cryoc", "cert", *args)


def raw(pem):
    return base64.b64decode(b"".join(pem.splitlines()[1:-1]), validate=True)


def encode(value):
    return (json.dumps(value, indent=2, sort_keys=True) + "\n").encode()


def update(network, *, check=False, verify_private=False, init_ca=False, rotate=None):
    nodes = network["nodes"]
    if rotate and rotate not in nodes:
        raise SystemExit("unknown node")
    directory = Path("system/modules/cryonet/_generated")
    ca, secret = directory / "ca.crt", directory / "ca.key.admin"
    changed = False
    if init_ca:
        if check or ca.exists() or secret.exists():
            raise SystemExit("initialization needs an empty CA directory and a writable run")
        with scratch() as tmp:
            key, crt = Path(tmp) / "key", Path(tmp) / "cert"
            cert("ca", "--name", network["name"], "--duration", "87600h",
                 "--subnets", ",".join(network["prefixes"].values()),
                 "--out-crt", crt, "--out-key", key)
            write(secret, encrypt(secret, key.read_bytes()))
            write(ca, crt.read_bytes())
            changed = True
    if not ca.exists():
        raise SystemExit("Run update-cryonet-certs --init-ca in the offline signing environment")
    root = json.loads(cert("inspect", ca, "--json"))
    if set(root["allowed_subnets"]) != set(network["prefixes"].values()):
        raise SystemExit("CA subnets do not match the declared network")
    inventory = dict(network, issuer=root["fingerprint"], nodes={}, durationHours=4320)
    for name, node in nodes.items():
        folder = Path(node["dir"])
        pub, key, crt = [folder / f"cryonet.{ext}" for ext in ("pub", "key", "crt")]
        if name != rotate and pub.exists() != key.exists():
            raise SystemExit(f"{name}: incomplete key pair, recover it or explicitly rotate")
        expected = dict(name=name, routes=node["routes"], capabilities=int(node["relay"]))
        inventory["nodes"][name] = expected
        with scratch() as tmp:
            tmp = Path(tmp)
            create = name == rotate or not pub.exists()
            if check and create:
                raise SystemExit(f"{name}: missing key pair or rotation requested")
            if create:
                cert("keygen", "--out-pub", tmp / "pub", "--out-key", tmp / "key")
            public = tmp / "pub" if create else pub
            expected["public_key"] = raw(public.read_bytes()).hex()
            if create or verify_private:
                private = (tmp / "key").read_bytes() if create else decrypt(key)
                actual = X25519PrivateKey.from_private_bytes(raw(private)).public_key()
                if actual.public_bytes_raw().hex() != expected["public_key"]:
                    raise SystemExit(f"{name}: private and public keys disagree")

            def valid(path):
                item = json.loads(cert("inspect", path, "--json", "--interface-prefix", node["prefix"]))
                return (all(item[k] == v for k, v in expected.items())
                        and item["issuer"] == root["fingerprint"]
                        and item["not_after"] > time.time() + 30 * 86400
                        and item["not_after"] - item["not_before"] == inventory["durationHours"] * 3600
                        and cert("verify", "--ca", ca, "--cert", path) is not None)

            if not create and crt.exists():
                try:
                    if valid(crt):
                        continue
                except subprocess.CalledProcessError:
                    pass
            if check:
                raise SystemExit(f"{name}: node needs signing")
            signing = tmp / "ca.key"
            signing.write_bytes(decrypt(secret))
            candidate = tmp / "crt"
            cert("sign", "--name", name, "--in-pub", public, "--ca-crt", ca,
                 "--ca-key", signing, "--caps", "relay" if node["relay"] else "none",
                 "--duration", f'{inventory["durationHours"]}h',
                 *(arg for ip in node["routes"] for arg in ("--ip", ip)), "--out-crt", candidate)
            if not valid(candidate):
                raise SystemExit(f"{name}: failed post-signing verification")
            if create:
                write(key, encrypt(key, private))
                write(pub, public.read_bytes())
            write(crt, candidate.read_bytes())
            changed = True

    lock = Path("cryonet-topology.lock")
    if check:
        if not lock.exists() or lock.read_bytes() != encode(inventory):
            raise SystemExit("cryonet-topology.lock needs updating")
    else:
        changed |= write(lock, encode(inventory))
    return changed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--init-ca", action="store_true")
    parser.add_argument("--rotate", metavar="NODE")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--hook", action="store_true")
    parser.add_argument("--verify-private", action="store_true")
    args = parser.parse_args()
    changed = update(manifest("cryonet"), check=args.check, verify_private=args.verify_private,
                     init_ca=args.init_ca, rotate=args.rotate)
    if changed and args.hook:
        raise SystemExit("Review the updated identities and topology lock before committing")


if __name__ == "__main__":
    main()
