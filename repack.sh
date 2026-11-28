#!/data/data/com.termux/files/usr/bin/bash
# Repackage a media app under another package name (default: soundcloud)
# Short names: spotify ytm apple netease soundcloud qq qqlite qqlite2 qqpad (or any full package name)
# so RedMagic's Magic Island accepts it. Usage: bash repack.sh in.apk [new] [old]   e.g. bash repack.sh ArchiveTune.apk spotify moe.rukamori.archivetune
# Needs: pkg install python openjdk-21 apksigner
set -e
IN="$1"; NEW="${2:-soundcloud}"; OLD="${3:-com.metrolist.music}"
alias_pkg() { case "$1" in
  spotify)    echo com.spotify.music ;;
  ytm)        echo com.google.android.apps.youtube.music ;;
  apple)      echo com.apple.android.music ;;
  netease)    echo com.netease.cloudmusic ;;
  soundcloud) echo com.soundcloud.android ;;
  qq)         echo com.tencent.qqmusic ;;
  qqlite)     echo com.tencent.qqmusiclite ;;
  qqlite2)    echo com.tencent.qqmusiclite.universal ;;
  qqpad)      echo com.tencent.qqmusicpad ;;
  *)          echo "$1" ;;
esac; }
NEW=$(alias_pkg "$NEW"); OLD=$(alias_pkg "$OLD")
echo "Renaming $OLD -> $NEW"
[ -f "$IN" ] || { echo "usage: $0 input.apk [new.package] [old.package]"; exit 1; }
for t in python3 keytool apksigner; do command -v $t >/dev/null || { echo "missing: $t"; exit 1; }; done
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
cat > "$W/axml_patch.py" <<'PY'
import struct, sys, zipfile

def read_pool(d, off):
    typ, hsize, size, scount, stcount, flags, sstart, ststart = struct.unpack_from('<HHIIIIII', d, off)
    assert typ == 0x0001 and stcount == 0, (typ, stcount)
    utf8 = bool(flags & 0x100)
    offs = struct.unpack_from('<%dI' % scount, d, off + hsize)
    base = off + sstart
    strs = []
    for o in offs:
        p = base + o
        if utf8:
            n = d[p]; p += 1
            if n & 0x80: n = ((n & 0x7f) << 8) | d[p]; p += 1
            bl = d[p]; p += 1
            if bl & 0x80: bl = ((bl & 0x7f) << 8) | d[p]; p += 1
            strs.append(d[p:p+bl].decode('utf-8'))
        else:
            n = struct.unpack_from('<H', d, p)[0]; p += 2
            if n & 0x8000:
                n = ((n & 0x7fff) << 16) | struct.unpack_from('<H', d, p)[0]; p += 2
            strs.append(d[p:p+n*2].decode('utf-16-le'))
    return strs, utf8, size, flags

def enc(s, utf8):
    if utf8:
        b = s.encode('utf-8'); n = len(s)
        def ln(x): return bytes([x]) if x < 0x80 else bytes([0x80 | (x >> 8), x & 0xff])
        return ln(n) + ln(len(b)) + b + b'\0'
    b = s.encode('utf-16-le'); n = len(s)
    assert n < 0x8000
    return struct.pack('<H', n) + b + b'\0\0'

def patch(d, fn):
    assert struct.unpack_from('<HH', d, 0) == (0x0003, 8)
    off = 8
    strs, utf8, psize, flags = read_pool(d, off)
    new = [fn(s) for s in strs]
    changed = [(a, b) for a, b in zip(strs, new) if a != b]
    blobs = [enc(s, utf8) for s in new]
    offs, cur = [], 0
    for b in blobs: offs.append(cur); cur += len(b)
    data = b''.join(blobs)
    while len(data) % 4: data += b'\0'
    hsize = 28
    sstart = hsize + 4 * len(blobs)
    pool = struct.pack('<HHIIIIII', 1, hsize, sstart + len(data), len(blobs), 0, flags, sstart, 0)
    pool += struct.pack('<%dI' % len(offs), *offs) + data
    out = d[:8] + pool + d[off + psize:]
    out = out[:4] + struct.pack('<I', len(out)) + out[8:]
    return out, changed

OLD, NEW = sys.argv[3], sys.argv[4]
DEX = b''
def in_code(s):
    b = s.encode()
    return (b + b'\0') in DEX or (b'L' + s.replace('.', '/').encode() + b';\0') in DEX
def rule(s):
    if s == OLD: return NEW
    if s.startswith(OLD + '.'):
        if s.endswith('.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'): return NEW + s[len(OLD):]
        # keep real class names, literals the code uses, and action strings
        if any(k in s for k in ('.action.', '.widget.')) or in_code(s): return s
        return NEW + s[len(OLD):]
    return s

if __name__ == '__main__':
    src, dst = sys.argv[1], sys.argv[2]
    zin = zipfile.ZipFile(src)
    DEX = b''.join(zin.read(n) for n in zin.namelist() if n.endswith('.dex'))
    out, changed = patch(zin.read('AndroidManifest.xml'), rule)
    for a, b in changed: print(f'{a}  ->  {b}')
    with zipfile.ZipFile(dst, 'w') as zout:
        for it in zin.infolist():
            if it.filename.startswith('META-INF/') and it.filename.rsplit('.', 1)[-1] in ('SF', 'RSA', 'DSA', 'EC', 'MF'):
                continue
            data = out if it.filename == 'AndroidManifest.xml' else zin.read(it.filename)
            zi = zipfile.ZipInfo(it.filename, it.date_time)
            zi.compress_type = it.compress_type
            zi.external_attr = it.external_attr
            if it.compress_type == zipfile.ZIP_STORED:
                al = 4096 if it.filename.endswith('.so') else 4
                zi.extra = b'\0' * ((-(zout.fp.tell() + 30 + len(it.filename.encode()))) % al)
            zout.writestr(zi, data)

PY
python3 "$W/axml_patch.py" "$IN" "$W/unsigned.apk" "$OLD" "$NEW"
KS="$HOME/.repack.jks"
[ -f "$KS" ] || keytool -genkeypair -keystore "$KS" -storepass changeit -keypass changeit -alias k -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=repack"
OUT="${IN%.apk}-$NEW.apk"
apksigner sign --ks "$KS" --ks-pass pass:changeit --key-pass pass:changeit --out "$OUT" "$W/unsigned.apk"
apksigner verify "$OUT" && echo "Done: $OUT"
