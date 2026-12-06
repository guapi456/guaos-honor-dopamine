"""Build the branded GuaOS package from the pinned, unmodified Sileo vendor deb."""

import argparse
import hashlib
import io
import json
import plistlib
import struct
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE_HASH = "8e3c90e5a7d32f4ca207a0ac30d3cfa8a13dca86a2b4e11cb3f9e5c68d7bc97a"
STORE_ID = "com.guapioss.GuaOSStore"
PACKAGE_ID = "com.guapioss.guaos"


def read_ar(raw):
    if not raw.startswith(b"!<arch>\n"):
        raise ValueError("Not a Debian ar archive")
    result = {}
    offset = 8
    while offset < len(raw):
        header = raw[offset:offset + 60]
        if len(header) != 60 or header[58:] != b"`\n":
            raise ValueError("Invalid ar member")
        size = int(header[48:58])
        name = header[:16].decode("ascii").strip().rstrip("/")
        result[name] = raw[offset + 60:offset + 60 + size]
        offset += 60 + size + size % 2
    return result


def write_ar(members):
    raw = bytearray(b"!<arch>\n")
    for name, data in members.items():
        header = f"{name + '/':<16}{0:<12}{0:<6}{0:<6}{'100644':<8}{len(data):<10}`\n"
        assert len(header) == 60
        raw.extend(header.encode("ascii"))
        raw.extend(data)
        if len(data) % 2:
            raw.extend(b"\n")
    return bytes(raw)


def sections(raw):
    if raw[:4] != b"\xcf\xfa\xed\xfe":
        raise ValueError("Expected the pinned thin arm64 Mach-O")
    cursor = 32
    result = {}
    for _ in range(struct.unpack_from("<I", raw, 16)[0]):
        command, size = struct.unpack_from("<II", raw, cursor)
        if command == 0x19:
            for index in range(struct.unpack_from("<I", raw, cursor + 64)[0]):
                start = cursor + 72 + index * 80
                name = raw[start:start + 16].split(b"\0", 1)[0].decode()
                length = struct.unpack_from("<Q", raw, start + 40)[0]
                offset = struct.unpack_from("<I", raw, start + 48)[0]
                result[name] = (offset, length)
        cursor += size
    return result


def wide_moves(register, text, chunks):
    value = int.from_bytes(text, "little")
    return b"".join(struct.pack("<I", (0xD2800000 if i == 0 else 0xF2800000) |
        (i << 21) | (((value >> (16 * i)) & 0xFFFF) << 5) | register) for i in range(chunks))


def patch_binary(raw):
    data = bytearray(raw)
    mapping = {
        b"org.coolstar.SileoStore": STORE_ID.encode(),
        b"org.coolstar.sileo": PACKAGE_ID.encode(),
        b"org.coolstar.Sileo": b"com.guapioss.GuaOS",
        b"/Applications/Sileo.app": b"/Applications/GuaOS.app",
        b"sileo://package/": b"guaos://package/",
    }
    segment = sections(raw)
    start, length = segment["__cstring"]
    strings = bytes(data[start:start + length])
    for before, after in mapping.items():
        assert len(before) == len(after)
        strings = strings.replace(before, after)
    data[start:start + length] = strings
    start, length = segment["__text"]
    text = bytes(data[start:start + length])
    patches = []
    # Swift embeds these short strings directly as wide-immediate instructions.
    # Both URL paths and the title need updating; Swift module names stay intact.
    for register, before, after, chunks, count in [
        (8, b"sileo", b"guaos", 3, 2),
        (2, b"sileo", b"guaos", 3, 2),
        (0, b"Sileo", b"GuaOS", 3, 2),
        (8, b"sileo://", b"guaos://", 4, 1),
    ]:
        old = wide_moves(register, before, chunks)
        new = wide_moves(register, after, chunks)
        if text.count(old) != count:
            raise ValueError(f"Unexpected pinned Swift literal count: {before!r}/x{register}")
        positions = [i for i in range(0, len(text), 4) if text.startswith(old, i)]
        if len(positions) != count:
            raise ValueError("Unaligned instruction patch")
        for offset in positions:
            patches.append({"offset": hex(start + offset), "old": before.decode(), "new": after.decode()})
        text = text.replace(old, new)
    data[start:start + length] = text
    return bytes(data), patches


def patch_helper(raw):
    start, length = sections(raw)["__cstring"]
    strings = raw[start:start + length]
    before = b"/Applications/Sileo.app/Sileo"
    after = b"/Applications/GuaOS.app/GuaOS"
    if strings.count(before + b"\0") != 1:
        raise ValueError("Unexpected pinned helper parent executable path")
    # Keep parent-path authentication and the SILEO protocol, adapting only
    # the renamed caller path and human-readable diagnostics.
    patched = strings.replace(before, after).replace(b"Sileo", b"GuaOS")
    return raw[:start] + patched + raw[start + length:]


def replace_values(value, chinese=False):
    if isinstance(value, str):
        return value.replace("Sileo", "\u8363\u8000\u5546\u57ce" if chinese else "GuaOS")
    if isinstance(value, list):
        return [replace_values(item, chinese) for item in value]
    if isinstance(value, dict):
        return {key: replace_values(item, chinese) for key, item in value.items()}
    return value


def tar_tree(directory, original_metadata):
    output = io.BytesIO()
    with tarfile.open(fileobj=output, mode="w:xz", format=tarfile.GNU_FORMAT) as archive:
        for path in sorted(directory.rglob("*")):
            name = "./" + path.relative_to(directory).as_posix()
            info = archive.gettarinfo(str(path), arcname=name)
            old_name = name.replace("/GuaOS.app", "/Sileo.app")
            if old_name.endswith("/GuaOS"):
                old_name = old_name[:-5] + "Sileo"
            old = original_metadata.get(old_name)
            info.uid = info.gid = 0
            info.uname = info.gname = "root"
            info.mtime = 0
            info.mode = old.mode if old else (0o755 if path.is_dir() else 0o644)
            if info.isfile():
                with path.open("rb") as stream:
                    archive.addfile(info, stream)
            else:
                archive.addfile(info)
    return output.getvalue()


def sign_store(app, entitlements, stage):
    # Seal resources after signing helpers; keep each executable's own privileges.
    signed = []
    for path in sorted(app.rglob("*")):
        if not path.is_file() or path.name == "GuaOS":
            continue
        with path.open("rb") as stream:
            magic = stream.read(4)
        if magic not in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe"):
            continue
        original = subprocess.check_output(["ldid", "-e", str(path)])
        command = ["codesign", "--force", "--sign", "-", "--timestamp=none",
            "--generate-entitlement-der"]
        if original:
            helper_entitlements = stage / "helper-entitlements.plist"
            helper_entitlements.write_bytes(original)
            command += ["--entitlements", str(helper_entitlements)]
        subprocess.run(command + [str(path)], check=True)
        subprocess.run(["codesign", "--verify", "--strict", str(path)], check=True)
        restored = subprocess.check_output(["ldid", "-e", str(path)])
        if (plistlib.loads(restored) if restored else {}) != (plistlib.loads(original) if original else {}):
            raise ValueError(f"Helper entitlements changed: {path.name}")
        signed.append(path.relative_to(app).as_posix())
    entitlement_path = stage / "entitlements.plist"
    entitlement_path.write_bytes(plistlib.dumps(entitlements))
    subprocess.run(["codesign", "--force", "--sign", "-", "--timestamp=none",
        "--generate-entitlement-der", "--entitlements", str(entitlement_path), str(app)], check=True)
    subprocess.run(["codesign", "--verify", "--deep", "--strict", "--verbose=2", str(app)], check=True)
    restored = plistlib.loads(subprocess.check_output(["ldid", "-e", str(app / "GuaOS")]))
    if restored != entitlements:
        raise ValueError("Store entitlements changed during bundle signing")
    return {"method": "codesign ad-hoc, inside-out", "deep_strict_verified": True,
        "entitlements_verified": True, "executables": signed + ["GuaOS"]}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--unsigned-check", action="store_true",
        help="Validate transformations on a non-macOS host without emitting a package.")
    args = parser.parse_args()
    source = ROOT / "Vendor/sileo-2.5.1.deb"
    raw = source.read_bytes()
    if hashlib.sha256(raw).hexdigest() != SOURCE_HASH:
        raise ValueError("Vendor Sileo checksum mismatch")
    members = read_ar(raw)
    metadata = {}
    with tempfile.TemporaryDirectory(prefix="guaos-store-") as temporary:
        stage = Path(temporary)
        for kind in ("control", "data"):
            destination = stage / kind
            destination.mkdir()
            member = next(value for name, value in members.items() if name.startswith(kind + ".tar"))
            with tarfile.open(fileobj=io.BytesIO(member)) as archive:
                metadata[kind] = {info.name: info for info in archive.getmembers()}
                archive.extractall(destination, filter="data")
        app = stage / "data/var/jb/Applications/Sileo.app"
        executable = app / "Sileo"
        original_binary = executable.read_bytes()
        entitlements = b""
        if not args.unsigned_check:
            entitlements = subprocess.check_output(["ldid", "-e", str(executable)])
        patched, patches = patch_binary(original_binary)
        executable.write_bytes(patched)
        helper = app / "giveMeRoot"
        helper.write_bytes(patch_helper(helper.read_bytes()))
        info = plistlib.loads((app / "Info.plist").read_bytes())
        info["CFBundleIdentifier"] = STORE_ID
        info["CFBundleExecutable"] = "GuaOS"
        info["CFBundleName"] = "GuaOS"
        info["CFBundleDisplayName"] = "\u8363\u8000\u5546\u57ce"
        info["CFBundleURLTypes"] = [{"CFBundleTypeRole": "Viewer", "CFBundleURLName": "GuaOS",
            "CFBundleURLSchemes": ["guaos", "sileo"]}]
        for shortcut in info.get("UIApplicationShortcutItems", []):
            shortcut["UIApplicationShortcutItemType"] = shortcut["UIApplicationShortcutItemType"].replace(
                "org.coolstar.SileoStore", STORE_ID)
        # BGTask IDs and storyboard/nib names are ABI contracts with the unchanged
        # compiled Swift code, not product labels.
        for field in ("CFBundleDocumentTypes", "UTImportedTypeDeclarations", "NSFaceIDUsageDescription"):
            info[field] = replace_values(info[field])
        info["CFBundleIcons"]["CFBundlePrimaryIcon"] = {
            "CFBundleIconFiles": ["GuaOSIcon"], "UIPrerenderedIcon": True}
        info["CFBundleIcons~ipad"]["CFBundlePrimaryIcon"] = {
            "CFBundleIconFiles": ["GuaOSIcon", "GuaOSPad"], "UIPrerenderedIcon": True}
        (app / "Info.plist").write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
        for path in app.rglob("Info.plist"):
            if path == app / "Info.plist":
                continue
            nested_info = plistlib.loads(path.read_bytes())
            if nested_info.get("CFBundleIdentifier") == "org.coolstar.SileoStore":
                nested_info["CFBundleIdentifier"] = STORE_ID
                path.write_bytes(plistlib.dumps(nested_info, fmt=plistlib.FMT_BINARY))
        for path in app.rglob("*.strings"):
            values = plistlib.loads(path.read_bytes())
            path.write_bytes(plistlib.dumps(replace_values(values, "zh" in path.parent.name),
                fmt=plistlib.FMT_BINARY))
        image = Image.open(ROOT / "Branding/GuaOSStore.png").convert("RGB")
        for name, size in {"GuaOSIcon@2x.png": 120, "GuaOSIcon@3x.png": 180,
                           "GuaOSPad@2x.png": 152, "GuaOSIcon.png": 60,
                           "GuaOSIcon83.5@2x.png": 167}.items():
            image.resize((size, size), Image.Resampling.LANCZOS).save(app / name)
        executable.rename(app / "GuaOS")
        renamed = app.with_name("GuaOS.app")
        app.rename(renamed)
        app = renamed
        control_file = stage / "control/control"
        fields = {}
        for line in control_file.read_text().splitlines():
            key, value = line.split(":", 1)
            fields[key] = value.strip()
        fields.update({"Package": PACKAGE_ID, "Name": "\u8363\u8000\u5546\u57ce",
            "Description": "GuaOS package manager, based on Sileo 2.5.1",
            "Provides": "org.coolstar.sileo (= 2.5.1), guaos-sileo (= 2.5.1)",
            "Conflicts": "org.coolstar.sileo", "Replaces": "org.coolstar.sileo",
            "Icon": "file:///Applications/GuaOS.app/GuaOSIcon@3x.png"})
        fields.pop("SileoDepiction", None)
        control_file.write_text("".join(f"{key}: {value}\n" for key, value in fields.items()), encoding="utf-8")
        for name in ("postinst", "prerm"):
            path = stage / "control" / name
            text = path.read_text().replace("/Applications/Sileo.app", "/Applications/GuaOS.app")
            path.write_text(text, encoding="utf-8")
        report = {"vendor_sha256": SOURCE_HASH, "package": PACKAGE_ID, "bundle": STORE_ID,
            "swift_module": "Sileo (ABI preserved)", "instruction_patches": patches,
            "helper_parent_executable": "/Applications/GuaOS.app/GuaOS"}
        if args.unsigned_check:
            print(json.dumps(report, indent=2))
            print("PASS: vendor checksum, Mach-O literal expectations, metadata, localizations, icons; no unsigned deb emitted")
            return
        values = plistlib.loads(entitlements)
        groups = values.get("keychain-access-groups", [])
        values["keychain-access-groups"] = list(dict.fromkeys(groups + ["com.guapioss.GuaOS"]))
        report["signing"] = sign_store(app, values, stage)
        output = ROOT / "Application/Dopamine/Resources/guaos.deb"
        output.write_bytes(write_ar({"debian-binary": b"2.0\n",
            "control.tar.xz": tar_tree(stage / "control", metadata["control"]),
            "data.tar.xz": tar_tree(stage / "data", metadata["data"])}))
        report["output_sha256"] = hashlib.sha256(output.read_bytes()).hexdigest()
        (output.parent / "guaos-store-build.json").write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps(report, indent=2))


def prepare_app_branding():
    image = Image.open(ROOT / "Branding/Honor.png").convert("RGB")
    assets = ROOT / "Application/Dopamine/Assets.xcassets"
    for iconset in assets.glob("AppIcon*.appiconset"):
        contents = json.loads((iconset / "Contents.json").read_text())
        for entry in contents.get("images", []):
            if not entry.get("filename"):
                continue
            points = float(entry["size"].split("x")[0])
            scale = float(entry.get("scale", "1x").rstrip("x"))
            size = round(points * scale)
            image.resize((size, size), Image.Resampling.LANCZOS).save(iconset / entry["filename"])
    for scale in (1, 2, 3):
        name = "Honor.png" if scale == 1 else f"Honor@{scale}x.png"
        image.resize((160 * scale, 160 * scale), Image.Resampling.LANCZOS).save(assets / "HonorBrand.imageset" / name)
    store = Image.open(ROOT / "Branding/GuaOSStore.png").convert("RGB")
    picker = assets / "Package Managers/GuaOS.imageset/AppIcon83.5x83.5@2x.png"
    store.resize((167, 167), Image.Resampling.LANCZOS).save(picker)


if __name__ == "__main__":
    main()
    if "--unsigned-check" not in sys.argv:
        prepare_app_branding()
