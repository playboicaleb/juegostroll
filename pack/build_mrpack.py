"""Genera el .mrpack. Los mods ajenos van como enlaces a Modrinth: no se redistribuyen.

Uso: python pack/build_mrpack.py [--no-verify]
"""
import hashlib
import json
import sys
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROPS = dict(
    line.split("=", 1)
    for line in (ROOT / "gradle.properties").read_text("utf-8").splitlines()
    if "=" in line and not line.startswith("#")
)


def verify(mod):
    request = urllib.request.Request(mod["url"], headers={"User-Agent": "minecraft-brothers-build"})
    with urllib.request.urlopen(request, timeout=120) as response:
        data = response.read()
    if len(data) != mod["size"]:
        sys.exit(f"{mod['file']}: tamano distinto ({len(data)})")
    for algorithm in ("sha1", "sha512"):
        if hashlib.new(algorithm, data).hexdigest() != mod[algorithm]:
            sys.exit(f"{mod['file']}: {algorithm} no coincide")
    print("Verificado", mod["file"])


def main():
    version = PROPS["mod_version"]
    jar = ROOT / "build/libs" / f"minecraft-brothers-{version}.jar"
    if not jar.exists():
        sys.exit(f"Falta {jar}: ejecuta antes ./gradlew build")
    mods = json.loads((ROOT / "pack/mods.json").read_text("utf-8"))
    if "--no-verify" not in sys.argv:
        for mod in mods:
            verify(mod)
    index = {
        "formatVersion": 1,
        "game": "minecraft",
        "versionId": version,
        "name": "Minecraft Brothers",
        "files": [
            {
                "path": f"mods/{mod['file']}",
                "hashes": {"sha1": mod["sha1"], "sha512": mod["sha512"]},
                "env": {"client": "required", "server": "unsupported"},
                "downloads": [mod["url"]],
                "fileSize": mod["size"],
            }
            for mod in mods
        ],
        "dependencies": {
            "minecraft": PROPS["minecraft_version"],
            "fabric-loader": PROPS["loader_version"],
        },
    }
    target = ROOT / "build/pack" / f"minecraft-brothers-{version}.mrpack"
    target.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("modrinth.index.json", json.dumps(index, indent=2))
        archive.write(jar, f"overrides/mods/{jar.name}")
        overrides = ROOT / "pack/overrides"
        for file in sorted(overrides.rglob("*")):
            if file.is_file():
                archive.write(file, f"overrides/{file.relative_to(overrides).as_posix()}")
    print("Creado", target)


if __name__ == "__main__":
    main()
