"""EMYDPI.zip, EMYDPI-Linux.tar.gz ve SHA256SUMS.txt dosyalarını üretir.

Aynı kaynaktan her üretim aynı baytları verir: dosya sırası, tarihler, izinler ve satır sonları sabittir.
Paneldeki güncelleme bu üç dosyayı adıyla okur, adları ve biçimleri değişmemeli.
"""
import argparse
import gzip
import hashlib
import io
from pathlib import Path
import re
import tarfile
import zipfile

WINDOWS = [
    "CHANGELOG.md", "EMYDPI.bat", "EMYDPI-Kur.bat", "LICENSE", "NASIL-CALISIR.md", "README.md",
    "emydpi.ps1", "emydpi-gui.ps1", "emydpi-proxy.cs", "emydpi-proxy.ps1",
    "emydpi-service.cs", "emydpi-service-install.ps1", "emydpi.ico", "tarifler.txt", "emydpi-dil.txt",
    "assets/logo.svg", "assets/banner.svg", "assets/flow.svg", "assets/menu.svg",
    "assets/gui.png", "assets/gui-log.png", "assets/gui-test.png", "assets/gui-sites.png", "assets/gui-ev-modu.png",
    "docs/KURULUM.md", "docs/EV-MODU.md", "docs/SORUN-COZME.md", "docs/DURUM.md", "docs/EKLENTI.md", "docs/DOGRULAMA.md",
    "eklenti/manifest.json", "eklenti/popup.html", "eklenti/popup.js", "eklenti/simge.png",
    "linux/README.md", "linux/emydpi.py", "linux/emydpi.sh",
]
LINUX = ["LICENSE", "linux/README.md", "linux/emydpi.py", "linux/emydpi.sh"]

ZIP_NAME, TAR_NAME, SUMS_NAME = "EMYDPI.zip", "EMYDPI-Linux.tar.gz", "SHA256SUMS.txt"
# Tek tık kurulum dosyası: paketin içinde de, tek başına indirilebilen dosya olarak da bulunur.
SETUP_NAME = "EMYDPI-Kur.bat"
# emydpi.ps1 (Expand-UpdatePackage) yalnızca bu biçimdeki adları kabul eder.
ENTRY_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*(/[A-Za-z0-9][A-Za-z0-9._-]*)*", re.ASCII)
# Sabit dosya tarihi: 1 Ocak 2026 00:00 UTC
ZIP_DATE, TAR_DATE = (2026, 1, 1, 0, 0, 0), 1767225600
BINARY = (".png", ".ico")
CRLF = (".bat", ".ps1", ".cs")  # .gitattributes ile aynı


def content(source, name):
    """Dosyanın paketteki hâli. Satır sonu, dosyanın nerede açıldığına göre değişmez."""
    data = (source / name).read_bytes()
    if name.endswith(BINARY):
        return data
    data = data.replace(b"\r\n", b"\n")
    return data.replace(b"\n", b"\r\n") if name.endswith(CRLF) else data


def version(source):
    match = re.search(rb"(?m)^\$Version = '(\d+\.\d+\.\d+)'", (source / "emydpi-gui.ps1").read_bytes())
    if not match:
        raise ValueError("emydpi-gui.ps1 içinde $Version okunamadı.")
    return match.group(1).decode("ascii")


def check_tag(source, tag):
    if tag != f"v{version(source)}":
        raise ValueError(f"Etiket ({tag}) paneldeki sürümle (v{version(source)}) aynı değil.")


def build(source, output):
    source, output = Path(source).resolve(), Path(output).resolve()
    names = sorted(set(WINDOWS) | set(LINUX))
    bad = [n for n in names if not ENTRY_NAME.fullmatch(n)]
    if bad:
        raise ValueError(f"Güncelleme bu adları kabul etmez: {', '.join(bad)}")
    missing = [n for n in names if not (source / n).is_file() or (source / n).is_symlink()]
    if missing:
        raise FileNotFoundError(f"Eksik dosya: {', '.join(missing)}")
    version(source)
    files = {n: content(source, n) for n in names}
    output.mkdir(parents=True, exist_ok=True)

    with zipfile.ZipFile(output / ZIP_NAME, "w") as archive:
        for name in sorted(WINDOWS):
            info = zipfile.ZipInfo(name, ZIP_DATE)
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            archive.writestr(info, files[name], compresslevel=9)

    raw = io.BytesIO()
    with tarfile.open(fileobj=raw, mode="w", format=tarfile.USTAR_FORMAT) as archive:
        for name in sorted(LINUX):
            info = tarfile.TarInfo(name)
            info.size, info.mtime = len(files[name]), TAR_DATE
            info.mode = 0o755 if name.endswith((".sh", ".py")) else 0o644
            archive.addfile(info, io.BytesIO(files[name]))
    with (output / TAR_NAME).open("wb") as target:
        with gzip.GzipFile(filename="", mode="wb", fileobj=target, compresslevel=9, mtime=0) as packed:
            packed.write(raw.getvalue())

    # Yazılanı geri oku.
    with zipfile.ZipFile(output / ZIP_NAME) as archive:
        if archive.namelist() != sorted(WINDOWS) or any(archive.read(n) != files[n] for n in WINDOWS):
            raise RuntimeError(f"{ZIP_NAME} doğrulanamadı.")
    with tarfile.open(output / TAR_NAME) as archive:
        if archive.getnames() != sorted(LINUX) or any(archive.extractfile(n).read() != files[n] for n in LINUX):
            raise RuntimeError(f"{TAR_NAME} doğrulanamadı.")

    (output / SETUP_NAME).write_bytes(files[SETUP_NAME])
    sums = "".join(f"{hashlib.sha256((output / n).read_bytes()).hexdigest()}  {n}\n" for n in (ZIP_NAME, TAR_NAME, SETUP_NAME))
    (output / SUMS_NAME).write_bytes(sums.encode("ascii"))
    return sums


def main():
    parser = argparse.ArgumentParser(description="EMYDPI paketlerini üretir.")
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--tag", help="Yayın etiketi. Paneldeki $Version ile aynı olmalı.")
    parser.add_argument("--print-version", action="store_true", help="Yalnızca sürümü yazar.")
    args = parser.parse_args()
    if args.tag:
        check_tag(args.source, args.tag)
    if args.print_version:
        print(version(args.source))
        return
    if not args.output:
        parser.error("--output gerekli")
    print(build(args.source, args.output), end="")


if __name__ == "__main__":
    main()
