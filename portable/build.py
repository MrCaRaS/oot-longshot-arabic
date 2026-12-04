"""Build a portable x64 installer from the developer's verified local inputs."""
import argparse
import hashlib
import json
import os
import struct
import subprocess
import tempfile
import zipfile
from pathlib import Path

import zstandard as zstd


def digest(data):
    return hashlib.sha256(data).hexdigest()


def game_dict(build):
    pack = (build / 'romfs/Pack/ZsDic.pack.zs').read_bytes()
    raw = zstd.ZstdDecompressor().decompress(pack)
    start = struct.unpack_from('<I', raw, 12)[0]
    count = struct.unpack_from('<H', raw, 26)[0]
    names = 32 + 16 * count + 8
    for i in range(count):
        _, name, lo, hi = struct.unpack_from('<IIII', raw, 32 + 16 * i)
        pos = names + (name & 0xffffff) * 4
        if raw[pos:raw.index(0, pos)] == b'zs.zsdic':
            return pack, start + lo, start + hi, raw[start + lo:start + hi]
    raise ValueError('Missing game translation dictionary')


def delta(source, target):
    # Each changed block refers to the corresponding clean block as a raw zstd
    # dictionary. Unchanged blocks are reconstructed directly from the game.
    block = 4 << 20
    parts = [struct.pack('<III', len(target), block, len(source))]
    for offset in range(0, len(target), block):
        wanted = target[offset:offset + block]
        base = source[offset:offset + block]
        frame = b''
        if base != wanted:
            dictionary = zstd.ZstdCompressionDict(base, zstd.DICT_TYPE_RAWCONTENT) if base else None
            frame = zstd.ZstdCompressor(level=12, dict_data=dictionary).compress(wanted)
        parts.extend([struct.pack('<I', len(frame)), frame])
    return b''.join(parts)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ('build', 'translation', 'zstd-dll', 'zstd-license', 'output'):
        parser.add_argument('--' + key, type=Path, required=True)
    args = parser.parse_args()
    here = Path(__file__).resolve().parent
    files = json.loads((args.translation / 'tools/patch.json').read_text('utf-8-sig'))['files']
    pack, start, end, dictionary = game_dict(args.build)
    manifest = dict(dictionaryHash=digest(pack), dictionaryStart=start, dictionaryLength=end-start,
                    baseMain=digest((args.build / '.longshot_exefs/main').read_bytes()), files=[])
    rtl = (args.build / 'mods/Arabic_OoT/exefs/arabic_rtl.pchtxt').read_bytes()
    fnv = 2166136261
    for byte in rtl:
        fnv = ((fnv ^ byte) * 16777619) & 0xffffffff
    if fnv != 0xf6fe02a2 or manifest['baseMain'] != '2591fb99008d0814f8056c3f36b36790048ed857ff0ae2bb3a4c1e37b960a4de':
        raise ValueError('Expected the validated Longshot RTL patch and clean Longshot main')
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        payload = work / 'translation.zip'
        with zipfile.ZipFile(payload, 'w', compression=zipfile.ZIP_DEFLATED) as out:
            for f in files:
                rel = f['romfs']
                if rel == 'exefs/main':
                    continue
                base = (args.build / 'romfs' / rel).read_bytes()
                edited = (args.translation / f['path']).read_bytes()
                if digest(base) not in f['original'] or digest(edited) != f['sha256']:
                    raise ValueError('Unexpected source file: ' + rel)
                used = zstd.get_frame_parameters(base).dict_id
                if used != zstd.get_frame_parameters(edited).dict_id or used not in (0, 1):
                    raise ValueError('Unexpected dictionary: ' + rel)
                unpack = zstd.ZstdDecompressor(dict_data=zstd.ZstdCompressionDict(dictionary) if used else None)
                raw_base, raw_mod = unpack.decompress(base), unpack.decompress(edited)
                name = str(len(manifest['files'])) + '.delta'
                patch = delta(raw_base, raw_mod)
                out.writestr(name, patch)
                manifest['files'].append(dict(path=rel, base=digest(base), raw=digest(raw_mod),
                                              originalTranslation=f['sha256'], patch=name, dictionary=bool(used),
                                              level=17 if used else (19 if 'rsizetable' in rel else 9)))
                print(rel, len(patch), 'delta bytes', flush=True)
            if len(manifest['files']) != 8:
                raise ValueError('Expected eight translation resources')
            out.writestr('manifest.json', json.dumps(manifest))
            out.writestr('arabic_rtl.pchtxt', rtl)
        exe = work / 'Arabic Installer.exe'
        csc = Path(os.environ['WINDIR']) / 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
        wpf = csc.parent / 'WPF'
        subprocess.run([str(csc), '/nologo', '/target:winexe', '/platform:x64', '/optimize+', '/codepage:65001',
                        '/r:System.Xaml.dll', '/r:System.Web.Extensions.dll',
                        *['/r:' + str(wpf / lib) for lib in ('WindowsBase.dll','PresentationCore.dll','PresentationFramework.dll')],
                        '/r:System.IO.Compression.dll', '/resource:' + str(payload) + ',translation',
                        '/resource:' + str(here / 'Installer.xaml') + ',window.xaml',
                        '/out:' + str(exe), str(here / 'Installer.cs'), str(here / 'ArabicWindow.cs')], check=True)
        temp_zip = args.output.with_suffix('.partial')
        with zipfile.ZipFile(temp_zip, 'w', compression=zipfile.ZIP_DEFLATED) as archive:
            for src, name in [(exe, exe.name), (args.zstd_dll, 'libzstd.dll'),
                              (args.zstd_license, 'Zstandard-LICENSE.txt'), (here/'README.txt', 'ابدأ هنا.txt'),
                              (here/'Check RTL.cmd', 'Check RTL.cmd')]:
                archive.write(src, name)
        os.replace(temp_zip, args.output)
        print(args.output, digest(args.output.read_bytes()))


if __name__ == '__main__':
    main()
