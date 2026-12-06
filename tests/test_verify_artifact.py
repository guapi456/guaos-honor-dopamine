import hashlib
import io
import plistlib
import struct
import sys
import tarfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from verify_artifact import macho_slices, verify_macho, verify_resources
from prepare_store import SOURCE_HASH, patch_helper, read_ar, sections


def signed_fixture():
    info = plistlib.dumps({"CFBundleIdentifier": "com.example.test"})
    resources = plistlib.dumps({"files": {}})
    entitlements = {"com.apple.private.security.no-sandbox": True}
    xml = plistlib.dumps(entitlements)
    entitlement_blob = struct.pack(">II", 0xFADE7171, 8 + len(xml)) + xml
    limit = 5000
    identifier = b"com.example.test\0"
    special_count = 5
    hash_offset = 44 + len(identifier) + special_count * 32
    directory_size = hash_offset + 2 * 32
    signature_size = 28 + directory_size + len(entitlement_blob)
    header = struct.pack("<8I", 0xFEEDFACF, 0x0100000C, 0, 2, 1, 16, 0, 0)
    command = struct.pack("<4I", 0x1D, 16, limit, signature_size)
    code = (header + command).ljust(limit, b"\x13")
    special = bytearray(special_count * 32)
    for slot, blob in ((1, info), (3, resources), (5, entitlement_blob)):
        offset = (special_count - slot) * 32
        special[offset:offset + 32] = hashlib.sha256(blob).digest()
    directory = struct.pack(">9I4BI", 0xFADE0C02, directory_size, 0x20001, 2,
        hash_offset, 44, special_count, 2, limit, 32, 2, 0, 12, 0)
    directory += identifier + special
    directory += b"".join(hashlib.sha256(code[start:start + 4096]).digest()
        for start in range(0, limit, 4096))
    signature = struct.pack(">7I", 0xFADE0CC0, signature_size, 2,
        0, 28, 5, 28 + len(directory)) + directory + entitlement_blob
    return code + signature, info, resources, entitlements


class SignatureTests(unittest.TestCase):
    def test_valid_pages_and_special_slots(self):
        raw, info, resources, entitlements = signed_fixture()
        summaries, actual = verify_macho(raw, info, resources)
        self.assertEqual(actual, entitlements)
        self.assertEqual(summaries[0]["pages"], 2)

    def test_corrupted_code_page(self):
        raw, info, resources, _ = signed_fixture()
        damaged = bytearray(raw)
        damaged[4100] ^= 1
        with self.assertRaisesRegex(ValueError, "Invalid code page 1"):
            verify_macho(damaged, info, resources)

    def test_corrupted_info_and_resources(self):
        raw, info, resources, _ = signed_fixture()
        for actual_info, actual_resources in ((info + b" ", resources), (info, resources + b" ")):
            with self.assertRaisesRegex(ValueError, "Invalid sealed signature slot"):
                verify_macho(raw, actual_info, actual_resources)

    def test_missing_sealed_resources(self):
        raw, info, _, _ = signed_fixture()
        with self.assertRaisesRegex(ValueError, "Missing sealed signature slot 3"):
            verify_macho(raw, info)

    def test_zero_hash_size_rejected(self):
        raw, info, resources, _ = signed_fixture()
        damaged = bytearray(raw)
        damaged[5000 + 28 + 36] = 0
        with self.assertRaisesRegex(ValueError, "Invalid signature hash size"):
            verify_macho(damaged, info, resources)

    def test_truncated_signature(self):
        raw, info, resources, _ = signed_fixture()
        with self.assertRaisesRegex(ValueError, "Truncated signature"):
            verify_macho(raw[:-1], info, resources)

    def test_invalid_fat_architecture_count(self):
        with self.assertRaisesRegex(ValueError, "Invalid architecture count"):
            macho_slices(b"\xca\xfe\xba\xbe" + struct.pack(">I", 42))

    def test_valid_universal_binary(self):
        raw, info, resources, entitlements = signed_fixture()
        header = struct.pack(">2I5I", 0xCAFEBABE, 1, 0x0100000C, 0, 28, len(raw), 0)
        summaries, actual = verify_macho(header + raw, info, resources)
        self.assertEqual(len(summaries), 1)
        self.assertEqual(actual, entitlements)


class ResourceTests(unittest.TestCase):
    def test_valid_resource_hashes(self):
        data = b"sealed asset"
        seals = plistlib.dumps({"files": {"asset": hashlib.sha1(data).digest()},
            "files2": {"asset": {"hash2": hashlib.sha256(data).digest()}}})
        self.assertEqual(verify_resources(seals, {"asset": data}.__getitem__), 1)

    def test_corrupt_resource(self):
        seals = plistlib.dumps({"files2": {"asset": {"hash2": hashlib.sha256(b"original").digest()}}})
        with self.assertRaisesRegex(ValueError, "Invalid resource seal"):
            verify_resources(seals, {"asset": b"modified"}.__getitem__)

    def test_missing_required_resource(self):
        seals = plistlib.dumps({"files2": {"asset": {"hash2": b"hash"}}})
        with self.assertRaisesRegex(ValueError, "Missing sealed resource"):
            verify_resources(seals, {}.__getitem__)

    def test_missing_optional_resource(self):
        seals = plistlib.dumps({"files2": {"optional": {"optional": True, "hash2": b"hash"}}})
        self.assertEqual(verify_resources(seals, {}.__getitem__), 0)


class StoreHelperTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        vendor = (Path(__file__).resolve().parents[1] / "Vendor/sileo-2.5.1.deb").read_bytes()
        if hashlib.sha256(vendor).hexdigest() != SOURCE_HASH:
            raise ValueError("Vendor Sileo checksum mismatch")
        members = read_ar(vendor)
        data = next(raw for name, raw in members.items() if name.startswith("data.tar"))
        with tarfile.open(fileobj=io.BytesIO(data)) as archive:
            helper = next(item for item in archive if item.name.endswith("/giveMeRoot"))
            cls.raw = archive.extractfile(helper).read()

    def test_rebranded_parent_authentication_path(self):
        patched = patch_helper(self.raw)
        self.assertEqual(len(patched), len(self.raw))
        self.assertIn(b"/Applications/GuaOS.app/GuaOS\0", patched)
        self.assertNotIn(b"/Applications/Sileo.app/Sileo\0", patched)
        start, length = sections(self.raw)["__cstring"]
        self.assertEqual(patched[:start], self.raw[:start])
        self.assertEqual(patched[start + length:], self.raw[start + length:])

    def test_unexpected_vendor_helper_rejected(self):
        damaged = self.raw.replace(b"/Applications/Sileo.app/Sileo", b"/Applications/Other.app/Other")
        with self.assertRaisesRegex(ValueError, "Unexpected pinned helper"):
            patch_helper(damaged)


if __name__ == "__main__":
    unittest.main()
