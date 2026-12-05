# CFA--ffmpeg

Az FFmpeg 9.1 CFA4-hoz készített, **nem módosított** előre fordított csomagjai (Linux x86_64).
A CFA4 szerkesztő (`ubuntuokos/CFA4-editor`) ezeket tölti le (`fetch-ffmpeg.sh`).

- Kiadás: `ffmpeg-9.1-cfa4-1`
- Támogatott rendszerek: Ubuntu 24.04 és Ubuntu 26.04, x86_64
- Licenc: GPL-3.0-or-later (`LICENSE`), forrásmegjelölés: `SOURCE.md`

## Letöltés és ellenőrzés

```bash
TAG=ffmpeg-9.1-cfa4-1
UBU=24.04   # vagy 26.04
gh release download "$TAG" -R ubuntuokos/CFA--ffmpeg \
  -p "cfa4-ffmpeg-9.1-ubuntu${UBU}-x86_64.tar.xz*"
sha256sum -c "cfa4-ffmpeg-9.1-ubuntu${UBU}-x86_64.tar.xz.sha256"
```

## SHA-256 (archívumok)

| Ubuntu | SHA-256 kezdete |
|---|---|
| 24.04 | `9279d6ab…` |
| 26.04 | `4206f931…` |

A teljes hash a `.sha256` fájlban van; a kiadás-workflow ellenőrzi.

## Kiadás létrehozása

Actions → „Release FFmpeg” → Run workflow (a CFA4-editor kiadásából másol, hash-ellenőrzéssel).
