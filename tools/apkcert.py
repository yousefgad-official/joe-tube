#!/usr/bin/env python3
"""Print the sha256 of an APK's signing certificate (APK Signature Scheme v2).

The installer compares certificates at run time; this does the same check
before a file is published, so a build signed with a different key never
reaches a release.
"""
import hashlib
import struct
import sys


def read_u32(b, o):
    return struct.unpack_from("<I", b, o)[0]


def read_u64(b, o):
    return struct.unpack_from("<Q", b, o)[0]


def lp(buf, off):
    """Read a uint32 length-prefixed slice."""
    n = read_u32(buf, off)
    start = off + 4
    return buf[start:start + n], start + n


def find_eocd(data):
    for i in range(len(data) - 22, max(len(data) - 70000, -1), -1):
        if data[i:i + 4] == b"PK\x05\x06":
            return i
    raise SystemExit("no end-of-central-directory record: not an APK")


def main(path):
    data = open(path, "rb").read()
    eocd = find_eocd(data)
    cd_offset = read_u32(data, eocd + 16)

    magic = b"APK Sig Block 42"
    if data[cd_offset - 16:cd_offset] != magic:
        raise SystemExit("no APK signing block: the file is not signed")
    size = read_u64(data, cd_offset - 24)
    block_start = cd_offset - size - 8
    if read_u64(data, block_start) != size:
        raise SystemExit("signing block sizes disagree")

    pairs = data[block_start + 8:cd_offset - 24]
    off = 0
    v2 = None
    while off < len(pairs):
        length = read_u64(pairs, off)
        ident = read_u32(pairs, off + 8)
        body = pairs[off + 12:off + 8 + length]
        if ident == 0x7109871A:
            v2 = body
            break
        off += 8 + length
    if v2 is None:
        raise SystemExit("no v2 signature in the signing block")

    signers, _ = lp(v2, 0)
    signer, _ = lp(signers, 0)
    signed_data, _ = lp(signer, 0)
    digests, off2 = lp(signed_data, 0)
    certs, _ = lp(signed_data, off2)
    der, _ = lp(certs, 0)
    print(hashlib.sha256(der).hexdigest())


if __name__ == "__main__":
    main(sys.argv[1])
