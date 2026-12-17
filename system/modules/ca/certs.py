"""Issue per-domain server certificates under the administrator's offline root."""
import argparse
from datetime import datetime, timedelta, timezone
from pathlib import Path
import re
import yaml

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID
from offline import decrypt, encrypt, manifest, run, write


def domains(instances):
    return sorted({name for inst in instances for name in inst["domains"]})


def update(instances, *, check=False, verify_private=False):
    directory = Path("system/modules/ca")
    root_path = directory / "root-ca.crt"
    root = x509.load_pem_x509_certificate(root_path.read_bytes())
    signer = None
    now = datetime.now(timezone.utc)
    rules = yaml.safe_load(Path(".sops.yaml").read_text())["creation_rules"]
    changed = False
    for domain in domains(instances):
        path = directory / "_generated" / domain
        crt, key = Path(f"{path}.crt"), Path(f"{path}.key")
        if not any(r.get("path_regex") == "^" + re.escape(str(key)) + "$" for r in rules):
            raise SystemExit(f"Run update-container-identities --apply for {key} before signing")
        if crt.exists() and key.exists():
            leaf = x509.load_pem_x509_certificate(crt.read_bytes())
            if verify_private:
                private = serialization.load_pem_private_key(decrypt(key), password=None)
                if leaf.public_key() != private.public_key():
                    raise SystemExit(f"{domain}: public and private keys disagree")
            sans = leaf.extensions.get_extension_for_class(x509.SubjectAlternativeName)
            if (sans.value.get_values_for_type(x509.DNSName) == [domain]
                    and leaf.not_valid_after_utc > now + timedelta(days=30)):
                run("openssl", "verify", "-purpose", "sslserver", "-verify_hostname", domain,
                    "-CAfile", root_path, crt)
                continue
        if check:
            raise SystemExit(f"{domain}: missing or expiring certificate")
        if signer is None:
            signer = serialization.load_pem_private_key(decrypt(directory / "root-ca.key.admin"), password=None)
            if root.public_key() != signer.public_key():
                raise SystemExit("Internal TLS root and signing key disagree")
        private = ec.generate_private_key(ec.SECP256R1())
        leaf = (x509.CertificateBuilder()
                .subject_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, domain)]))
                .issuer_name(root.subject)
                .public_key(private.public_key())
                .serial_number(x509.random_serial_number())
                .not_valid_before(now - timedelta(minutes=5))
                .not_valid_after(min(now + timedelta(days=365), root.not_valid_after_utc))
                .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
                .add_extension(x509.SubjectAlternativeName([x509.DNSName(domain)]), critical=False)
                .add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.SERVER_AUTH]), critical=False)
                .sign(signer, hashes.SHA256()))
        pem = serialization.Encoding.PEM
        encrypted = encrypt(key, private.private_bytes(
            pem, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
        changed |= write(key, encrypted)
        changed |= write(crt, leaf.public_bytes(pem))
    return changed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--verify-private", action="store_true")
    parser.add_argument("--list", action="store_true")
    args = parser.parse_args()
    instances = manifest("instances")
    if args.list:
        print(*domains(instances), sep="\n")
    else:
        update(instances, check=args.check, verify_private=args.verify_private)


if __name__ == "__main__":
    main()
