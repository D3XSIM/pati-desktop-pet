#!/usr/bin/env python3
"""Bir Pati sürümü için winget paket dosyalarını (manifest) üretir.

Dosyalar packaging/winget/manifests/d/D3XSIM/Pati/<sürüm>/ altına yazılır; bu klasör
microsoft/winget-pkgs deposundaki yerleşimle aynıdır, oraya PR olarak gönderilebilir.
Kurulum dosyasının SHA-256 özeti verilmezse GitHub'daki sürümden okunur (dosya indirilmez,
GitHub'ın "digest" alanı kullanılır).

Kullanım:
    python tools/winget_manifest.py 1.1.0
    python tools/winget_manifest.py 1.1.0 --sha256 <özet>
Doğrulama (Windows):
    winget validate --manifest packaging/winget/manifests/d/D3XSIM/Pati/1.1.0
"""
from __future__ import annotations

import datetime
import json
import os
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO = "D3XSIM/pati-desktop-pet"
PACKAGE = "D3XSIM.Pati"
PRODUCT_CODE = "{8915A2C5-3F80-4F43-858D-18446DC47CC7}_is1"   # installer/pati.iss AppId + "_is1"
MANIFEST_VERSION = "1.28.0"
SCHEMA = "# yaml-language-server: $schema=https://aka.ms/winget-manifest.{kind}.%s.schema.json\n" % MANIFEST_VERSION


def setup_name(version: str) -> str:
    return f"Pati-v{version}-windows-setup.exe"


def release_digest(version: str) -> tuple[str, str]:
    """(sha256, yayın tarihi) — GitHub API'den."""
    url = f"https://api.github.com/repos/{REPO}/releases/tags/v{version}"
    req = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json", "User-Agent": "PatiDesktopPet"})
    with urllib.request.urlopen(req, timeout=20) as r:
        data = json.load(r)
    for a in data.get("assets", []):
        if a.get("name") == setup_name(version):
            digest = a.get("digest") or ""
            if not digest.startswith("sha256:"):
                sys.exit("GitHub bu dosyanın özetini vermedi; --sha256 ile ver.")
            return digest[7:], (data.get("published_at") or "")[:10]
    sys.exit(f"{setup_name(version)} sürümde bulunamadı.")


def files(version: str, sha256: str, date: str) -> dict[str, str]:
    url = f"https://github.com/{REPO}/releases/download/v{version}/{setup_name(version)}"
    sha = sha256.upper()
    head = f"PackageIdentifier: {PACKAGE}\nPackageVersion: {version}\n"
    tail = f"ManifestVersion: {MANIFEST_VERSION}\n"
    installer = SCHEMA.format(kind="installer") + head + f"""InstallerType: inno
InstallModes:
- interactive
- silent
- silentWithProgress
UpgradeBehavior: install
ProductCode: '{PRODUCT_CODE}'
ReleaseDate: {date}
Installers:
- Architecture: x64
  Scope: user
  InstallerUrl: {url}
  InstallerSha256: {sha}
  InstallerSwitches:
    Custom: /CURRENTUSER
- Architecture: x64
  Scope: machine
  InstallerUrl: {url}
  InstallerSha256: {sha}
  InstallerSwitches:
    Custom: /ALLUSERS
ManifestType: installer
""" + tail
    common = f"""Publisher: D3XSIM
PublisherUrl: https://github.com/D3XSIM
PublisherSupportUrl: https://github.com/{REPO}/issues
PackageName: Pati
PackageUrl: https://github.com/{REPO}
License: MIT
LicenseUrl: https://github.com/{REPO}/blob/main/LICENSE
ReleaseNotesUrl: https://github.com/{REPO}/releases/tag/v{version}
"""
    en = SCHEMA.format(kind="defaultLocale") + head + "PackageLocale: en-US\n" + common + """ShortDescription: A pixel-art desktop pet with optional local AI chat.
Description: |-
  Pati is a pixel-art desktop pet that lives on your screen: it walks, sleeps, plays fetch and reacts to what you do.
  It can optionally chat using a model you run yourself (LM Studio, llama.cpp) or your own cloud API key.
  Works fully offline without AI; no telemetry.
Moniker: pati
Tags:
- desktop-pet
- virtual-pet
- pixel-art
- godot
- local-llm
- lm-studio
ManifestType: defaultLocale
""" + tail
    tr = SCHEMA.format(kind="locale") + head + "PackageLocale: tr-TR\n" + common + """ShortDescription: İsteğe bağlı yerel yapay zekâ sohbetli, piksel art masaüstü evcil hayvanı.
Description: |-
  Pati ekranında yaşayan piksel art bir evcil hayvan: yürür, uyur, top oynar ve yaptıklarına tepki verir.
  İstersen kendi çalıştırdığın modelle (LM Studio, llama.cpp) ya da kendi bulut API anahtarınla sohbet eder.
  Yapay zekâ olmadan da tamamen çevrimdışı çalışır; veri toplamaz.
Tags:
- masaustu-evcil-hayvan
- sanal-evcil-hayvan
- piksel-art
- godot
- yerel-llm
ManifestType: locale
""" + tail
    version_file = SCHEMA.format(kind="version") + head + "DefaultLocale: en-US\nManifestType: version\n" + tail
    return {
        f"{PACKAGE}.yaml": version_file,
        f"{PACKAGE}.installer.yaml": installer,
        f"{PACKAGE}.locale.en-US.yaml": en,
        f"{PACKAGE}.locale.tr-TR.yaml": tr,
    }


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        sys.exit(__doc__)
    version = args[0].lstrip("v")
    if "--sha256" in sys.argv:
        sha = sys.argv[sys.argv.index("--sha256") + 1]
        date = datetime.date.today().isoformat()
    else:
        sha, date = release_digest(version)
    if len(sha) != 64:
        sys.exit("SHA-256 özeti 64 karakter olmalı.")
    out = os.path.join(ROOT, "packaging", "winget", "manifests", "d", "D3XSIM", "Pati", version)
    os.makedirs(out, exist_ok=True)
    for name, text in files(version, sha, date).items():
        with open(os.path.join(out, name), "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
    print("yazıldı:", os.path.relpath(out, ROOT))


if __name__ == "__main__":
    main()
