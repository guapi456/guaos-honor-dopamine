"""Inspect a finished TIPA without installing it or assuming device behavior."""

import argparse
import hashlib
import io
import json
import plistlib
import struct
import tarfile
import zipfile
from pathlib import Path

from prepare_store import PACKAGE_ID, STORE_ID, read_ar


def require(condition, message):
    if not condition:
        raise ValueError(message)


def macho_slices(raw):
    require(len(raw) >= 8, "Truncated Mach-O header")
    if raw[:4] == b"\xcf\xfa\xed\xfe":
        return [raw]
    require(raw[:4] in (b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf"), "Expected arm64 Mach-O")
    count = struct.unpack_from(">I", raw, 4)[0]
    wide = raw[:4] == b"\xca\xfe\xba\xbf"
    require(0 < count <= (len(raw) - 8) // (32 if wide else 20), "Invalid architecture count")
    result = []
    for index in range(count):
        start = 8 + index * (32 if wide else 20)
        offset, size = struct.unpack_from(">QQ" if wide else ">II", raw, start + 8)
        require(offset + size <= len(raw), "Truncated universal binary")
        result.append(raw[offset:offset + size])
    return result


def verify_macho(raw, info=None, resources=None):
    summaries = []
    entitlements = None
    for data in macho_slices(raw):
        require(len(data) >= 32 and data[:4] == b"\xcf\xfa\xed\xfe",
            "Expected little-endian 64-bit slice")
        cursor = 32
        signature = None
        for _ in range(struct.unpack_from("<I", data, 16)[0]):
            require(cursor + 8 <= len(data), "Truncated load command")
            command, size = struct.unpack_from("<II", data, cursor)
            require(size >= 8 and cursor + size <= len(data), "Invalid load command")
            if command == 0x1D:
                require(size >= 16, "Invalid signature command")
                start, length = struct.unpack_from("<II", data, cursor + 8)
                require(start + length <= len(data), "Truncated signature")
                signature = data[start:start + length]
            cursor += size
        require(signature is not None, "Missing embedded signature")
        require(len(signature) >= 12, "Truncated signature superblob")
        magic, length, count = struct.unpack_from(">III", signature)
        require(magic == 0xFADE0CC0 and 12 + count * 8 <= length <= len(signature),
            "Invalid signature superblob")
        blobs = {}
        for index in range(count):
            kind, offset = struct.unpack_from(">II", signature, 12 + index * 8)
            require(kind not in blobs and 12 + count * 8 <= offset <= length - 8,
                "Invalid signature slot offset")
            _, size = struct.unpack_from(">II", signature, offset)
            require(size >= 8 and offset + size <= length, "Invalid signature slot")
            blobs[kind] = signature[offset:offset + size]
        directories = [blob for blob in blobs.values() if blob[:4] == b"\xfa\xde\x0c\x02"]
        require(directories, "Missing CodeDirectory")
        for directory in directories:
            require(len(directory) >= 44, "Truncated CodeDirectory")
            version, flags, hash_offset, identifier_offset, special, pages, code_limit = struct.unpack_from(
                ">7I", directory, 8)
            hash_size, hash_type, _, page_shift = struct.unpack_from(">4B", directory, 36)
            algorithm = {1: "sha1", 2: "sha256", 3: "sha256", 4: "sha384"}.get(hash_type)
            require(algorithm is not None and page_shift <= 20, "Unsupported signature hashing")
            require(hash_size == {1: 20, 2: 32, 3: 20, 4: 48}[hash_type],
                "Invalid signature hash size")
            require(44 <= identifier_offset < len(directory), "Invalid signing identifier offset")
            require(b"\0" in directory[identifier_offset:], "Unterminated signing identifier")
            require(hash_offset - special * hash_size >= 44, "Invalid special-slot table")
            require(code_limit <= len(data), "CodeDirectory exceeds slice")
            if version >= 0x20100:
                require(len(directory) >= 48, "Truncated scatter header")
                require(struct.unpack_from(">I", directory, 44)[0] == 0, "Scatter signatures are unsupported")
            page_size = 1 << page_shift if page_shift else code_limit
            require(page_size and pages == (code_limit + page_size - 1) // page_size, "Invalid page count")
            require(hash_offset + pages * hash_size <= len(directory), "Truncated page hashes")
            for index in range(pages):
                page = data[index * page_size:min((index + 1) * page_size, code_limit)]
                expected = directory[hash_offset + index * hash_size:hash_offset + (index + 1) * hash_size]
                require(hashlib.new(algorithm, page).digest()[:hash_size] == expected,
                    f"Invalid code page {index}")
            for slot, blob in {1: info, 2: blobs.get(2), 3: resources,
                               5: blobs.get(5), 7: blobs.get(7)}.items():
                if slot > special:
                    continue
                offset = hash_offset - slot * hash_size
                require(offset >= 0, "Invalid special-slot offset")
                expected = directory[offset:offset + hash_size]
                if any(expected):
                    require(blob is not None, f"Missing sealed signature slot {slot}")
                    require(hashlib.new(algorithm, blob).digest()[:hash_size] == expected,
                        f"Invalid sealed signature slot {slot}")
            identifier = directory[identifier_offset:].split(b"\0", 1)[0].decode()
            summaries.append({"identifier": identifier, "algorithm": algorithm, "pages": pages, "flags": flags})
        slice_entitlements = plistlib.loads(blobs[5][8:]) if 5 in blobs else {}
        require(entitlements is None or entitlements == slice_entitlements,
            "Architecture entitlements differ")
        entitlements = slice_entitlements
    return summaries, entitlements


def open_tar(raw):
    if raw[:4] == b"\x28\xb5\x2f\xfd":
        try:
            from compression import zstd
            raw = zstd.decompress(raw)
        except ImportError:
            import zstandard
            with zstandard.ZstdDecompressor().stream_reader(io.BytesIO(raw)) as stream:
                raw = stream.read()
    return tarfile.open(fileobj=io.BytesIO(raw))


def deb_members(raw, kind):
    members = read_ar(raw)
    return open_tar(next(value for name, value in members.items() if name.startswith(kind + ".tar")))


def control_fields(raw):
    with deb_members(raw, "control") as archive:
        control = next(item for item in archive if item.name.lstrip("./") == "control")
        text = archive.extractfile(control).read().decode()
    return dict(line.split(":", 1) for line in text.splitlines() if line and not line[0].isspace())


def verify_resources(raw, read):
    seals = plistlib.loads(raw)
    checked = set()
    for table in ("files", "files2"):
        for name, entry in seals.get(table, {}).items():
            if isinstance(entry, bytes):
                entry = {"hash": entry}
            try:
                data = read(name)
            except KeyError:
                require(entry.get("optional"), f"Missing sealed resource: {name}")
                continue
            require(any(key in entry for key in ("hash", "hash2", "symlink")),
                f"Unsupported resource seal: {name}")
            for key, algorithm in (("hash", "sha1"), ("hash2", "sha256")):
                if key in entry:
                    require(hashlib.new(algorithm, data).digest() == entry[key],
                        f"Invalid resource seal: {name}")
            if "symlink" in entry:
                require(data.decode() == entry["symlink"], f"Invalid symbolic link: {name}")
            checked.add(name)
    return len(checked)


def verify_store(raw):
    fields = {key: value.strip() for key, value in control_fields(raw).items()}
    require(fields["Package"] == PACKAGE_ID, "Wrong store package identity")
    require("org.coolstar.sileo (= 2.5.1)" in fields["Provides"], "Missing versioned Sileo alias")
    with deb_members(raw, "data") as archive:
        entries = {item.name.lstrip("./"): item for item in archive}
        root = "var/jb/Applications/GuaOS.app/"
        require(not any("/Sileo.app/" in name for name in entries), "Old store bundle path retained")
        read = lambda name: archive.extractfile(entries[root + name]).read()
        info_raw = read("Info.plist")
        info = plistlib.loads(info_raw)
        require(info["CFBundleIdentifier"] == STORE_ID and info["CFBundleExecutable"] == "GuaOS",
            "Wrong store bundle identity")
        require(info["CFBundleDisplayName"] == "\u8363\u8000\u5546\u57ce", "Wrong store display name")
        require(entries[root + "GuaOS"].mode == 0o755, "Store executable mode changed")
        require(entries[root + "giveMeRoot"].mode == 0o4755, "Setuid helper mode changed")
        require(entries[root + "giveMeRoot"].uid == 0, "Setuid helper is not root-owned")
        signatures, entitlements = verify_macho(read("GuaOS"), info_raw, read("_CodeSignature/CodeResources"))
        resource_count = verify_resources(read("_CodeSignature/CodeResources"), read)
        require("com.guapioss.GuaOS" in entitlements.get("keychain-access-groups", []),
            "Missing branded keychain access group")
        helper_raw = read("giveMeRoot")
        require(b"/Applications/GuaOS.app/GuaOS\0" in helper_raw,
            "Wrong helper parent executable path")
        require(b"/Applications/Sileo.app/Sileo\0" not in helper_raw,
            "Old helper parent executable path retained")
        helper, _ = verify_macho(helper_raw)
        for name, item in entries.items():
            require(item.uid == 0 and item.gid == 0, f"Non-root archive owner: {name}")
        from PIL import Image
        for name, size in (("GuaOSIcon@2x.png", 120), ("GuaOSIcon@3x.png", 180),
                           ("GuaOSPad@2x.png", 152)):
            image = Image.open(io.BytesIO(read(name)))
            require(image.size == (size, size), f"Wrong icon dimensions: {name}")
    with deb_members(raw, "control") as archive:
        for name in ("postinst", "prerm"):
            item = next(item for item in archive if item.name.lstrip("./") == name)
            require(item.mode == 0o755, f"Not executable: {name}")
    return {"package": fields["Package"], "version": fields["Version"],
        "bundle": STORE_ID, "signatures": signatures, "helper_signatures": helper,
        "sealed_resources": resource_count}


def verify_artifact(path, source_commit=None):
    with zipfile.ZipFile(path) as archive:
        require(archive.testzip() is None, "ZIP integrity check failed")
        root = "Payload/Honor.app/"
        read = lambda name: archive.read(root + name)
        info_raw = read("Info.plist")
        info = plistlib.loads(info_raw)
        require(info["CFBundleIdentifier"] == "com.guapioss.Honor", "Wrong app identity")
        require(info["CFBundleDisplayName"] == "\u8363\u8000", "Wrong app display name")
        require(info["CFBundleExecutable"] == "Honor", "Wrong app executable")
        if source_commit:
            require(len(source_commit) == 40 and all(c in "0123456789abcdef" for c in source_commit),
                "Invalid expected source commit")
            require(source_commit.encode() in read("Honor"), "Source commit not embedded in executable")
        signatures, entitlements = verify_macho(read("Honor"), info_raw, read("_CodeSignature/CodeResources"))
        resource_count = verify_resources(read("_CodeSignature/CodeResources"), read)
        nested_signatures = {}
        names = set(archive.namelist())
        for name in sorted(names):
            if name.endswith("/") or not name.startswith(root) or name == root + "Honor":
                continue
            data = archive.read(name)
            if data[:4] not in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf"):
                continue
            parent = name.rsplit("/", 1)[0] + "/"
            nested_info = archive.read(parent + "Info.plist") if parent + "Info.plist" in names else None
            nested_resources = archive.read(parent + "_CodeSignature/CodeResources") if parent + "_CodeSignature/CodeResources" in names else None
            nested_signatures[name[len(root):]], _ = verify_macho(data, nested_info, nested_resources)
            if nested_resources:
                verify_resources(nested_resources, lambda item, prefix=parent: archive.read(prefix + item))
        require(entitlements.get("com.apple.private.security.no-sandbox") is True, "Missing no-sandbox entitlement")
        require((archive.getinfo(root + "Honor").external_attr >> 16) & 0o111, "App is not executable")
        store = verify_store(read("guaos.deb"))
        packages = {}
        for filename, expected in (("libroot.deb", "libroot-guaos"),
                                   ("libkrw-dopamine.deb", "libkrw0-guaos"),
                                   ("basebin-link.deb", "guaos-basebin-link")):
            fields = {key: value.strip() for key, value in control_fields(read(filename)).items()}
            require(fields["Package"] == expected, f"Wrong package identity in {filename}")
            packages[filename] = {"package": expected, "version": fields["Version"]}
        runtime_signatures = {}
        with open_tar(read("basebin.tar")) as basebin:
            members = {item.name.lstrip("./"): item for item in basebin}
            files = set(members)
            for name, item in members.items():
                if not item.isfile():
                    continue
                data = basebin.extractfile(item).read()
                if data[:4] in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf"):
                    runtime_signatures[name], _ = verify_macho(data)
        for name in ("basebin/systemhook.dylib", "basebin/jbctl", "basebin/opainject",
                     "basebin/LaunchDaemons/com.guapioss.Honor.startup.plist"):
            require(name in files, f"Missing runtime payload: {name}")
    return {"artifact": path.name, "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "bundle": info["CFBundleIdentifier"], "version": info["CFBundleShortVersionString"],
        "source_commit": source_commit, "signatures": signatures, "sealed_resources": resource_count,
        "nested_signatures": nested_signatures, "store": store, "packages": packages,
        "runtime_signatures": runtime_signatures,
        "device_installation": "not established by archive inspection"}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("tipa", type=Path)
    parser.add_argument("--report", type=Path)
    parser.add_argument("--source-commit")
    args = parser.parse_args()
    report = verify_artifact(args.tipa, args.source_commit)
    text = json.dumps(report, indent=2) + "\n"
    if args.report:
        args.report.write_text(text, encoding="utf-8")
    print(text)


if __name__ == "__main__":
    main()
