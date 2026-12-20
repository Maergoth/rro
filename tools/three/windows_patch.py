"""File hashes and compressed HTTP ranges for an existing Windows ZIP."""
import gzip
import hashlib
import json
import struct
import zipfile


def index_bytes(archive, digest):
    entries = []
    with zipfile.ZipFile(archive) as z:
        for entry in z.infolist():
            if entry.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED) or entry.flag_bits & 1 or entry.is_dir():
                raise ValueError(f'Unsupported Windows ZIP entry {entry.filename}')
            # Local and central headers may contain different extra fields.
            z.fp.seek(entry.header_offset + 26)
            name, extra = struct.unpack('<HH', z.fp.read(4))
            offset = entry.header_offset + 30 + name + extra
            with z.open(entry) as data:
                sha = hashlib.file_digest(data, 'sha256').hexdigest()
            entries.append(dict(path=entry.filename, offset=offset, compressed=entry.compress_size,
                                size=entry.file_size, method=entry.compress_type, sha=sha))
    index = dict(format=1, digest=digest, length=archive.stat().st_size, files=entries)
    return gzip.compress(json.dumps(index, separators=(',', ':')).encode('ascii'), mtime=0)
