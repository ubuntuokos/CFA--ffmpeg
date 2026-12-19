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

A teljes hash a `.sha256` fájlban van; a `cfa4-full-validation` ellenőrzés vizsgálja (lent, „Ellenőrzések”).

## Kiadás létrehozása

A kiadásokat a CFA4-editor „CFA4 prebuilt FFmpeg” workflow-ja (`.github/workflows/cfa4-ffmpeg-prebuilt.yml`)
fordítja és tölti fel közvetlenül ide; ebben a tárolóban nincs kiadó workflow (R5.11: az FFmpeg egyetlen
forrása ez a tároló, semmi nem másol a CFA4-editor kiadásaiból). Lépések: lent, „Új kiadás létrehozása”.

## Használat más projektekből

Ez a tároló a CFA4 FFmpeg **tartós, nyilvános otthona**: a kiadások (Releases) archívumait bármelyik projekt
(CFA4-editor, CFA4-AI_modules, a BacklotHub és a többi, jelenleg 243 projekt) innen tölti le; a build nem fut újra minden
munkamenetben. A tároló és a kiadások nyilvánosak, a letöltéshez nem kell token.

A CFA4-editor és a CFA4-AI_modules ugyanazt a `scripts/dev/fetch-ffmpeg.sh`-t és ugyanazt a
`packaging/ffmpeg-version.env`-et használja (`CFA4_FFMPEG_PREBUILT_REPO=ubuntuokos/CFA--ffmpeg`); a régi
tároló kiadásaiból egyik sem tölt (R5.11).

### Mit hol találsz

| Mi | Érték |
|---|---|
| Tároló | `ubuntuokos/CFA--ffmpeg` → Releases |
| Címke | `ffmpeg-9.1-cfa4-1` |
| Archívum | `cfa4-ffmpeg-9.1-ubuntu24.04-x86_64.tar.xz` és `…ubuntu26.04-x86_64.tar.xz` |
| Ellenőrző fájl | `<archívum>.sha256` (minden archívum mellett) |
| SHA-256, Ubuntu 24.04 | `9279d6abeab339108b5dcd23c67ae4f33d79cd8cb063390fed9052fecbb5cb0f` |
| SHA-256, Ubuntu 26.04 | `4206f9313d5b5758ef3df9cefb25516e96dbb8a58a9e862e472d4066dd53ef43` |
| Tartalom | nem módosított upstream FFmpeg 9.1 (forrás SHA-256: lásd `SOURCE.md`), GPL-3.0-or-later |
| Telepítési hely | `/opt/cfa4/ffmpeg-9.1` (a könyvtárak RUNPATH-ja ide mutat, a hely nem változtatható) |

### Letöltés `gh`-val

```bash
TAG=ffmpeg-9.1-cfa4-1
UBU=$(. /etc/os-release && echo "$VERSION_ID")   # 24.04 vagy 26.04
gh release download "$TAG" -R ubuntuokos/CFA--ffmpeg \
  -p "cfa4-ffmpeg-9.1-ubuntu${UBU}-x86_64.tar.xz*"
sha256sum -c "cfa4-ffmpeg-9.1-ubuntu${UBU}-x86_64.tar.xz.sha256"
```

### Letöltés `curl`-lel (nincs `gh`)

```bash
TAG=ffmpeg-9.1-cfa4-1
UBU=26.04
F="cfa4-ffmpeg-9.1-ubuntu${UBU}-x86_64.tar.xz"
B="https://github.com/ubuntuokos/CFA--ffmpeg/releases/download/${TAG}"
curl -fLO "$B/$F" -O "$B/$F.sha256"
sha256sum -c "$F.sha256"
sudo mkdir -p /opt/cfa4 && sudo tar -xJf "$F" -C /opt/cfa4   # az archívum az ffmpeg-9.1/ mappát tartalmazza
```

Az ellenőrzés hibája (`FAILED`) esetén az archívumot ne csomagold ki és ne használd.
A CFA4-editorban mindez egy lépés: `scripts/dev/fetch-ffmpeg.sh` (a címke és a hash-ek a
`packaging/ffmpeg-version.env`-ben vannak rögzítve; részletek: `docs/ffmpeg.md` a CFA4-editorban).

### Verziók és címkék

- A címke alakja: `ffmpeg-<FFmpeg-verzió>-cfa4-<n>` (pl. `ffmpeg-9.1-cfa4-1`).
- **Kiadott archívumot soha nem cserélünk le.** Ha a build változik (más fordítási kapcsoló, javított csomag),
  az új kiadás új címkét kap (`…-cfa4-2`), új hash-ekkel.
- A projektek mindig **rögzített címkére és hash-re** hivatkoznak, soha nem a „latest”-re, így a build
  reprodukálható, és egy új kiadás nem tör el senkit.
- Új FFmpeg-verzióhoz új címke tartozik (`ffmpeg-9.2-cfa4-1`); a régi kiadások megmaradnak.

### Új kiadás létrehozása

1. A CFA4-editorban a `packaging/ffmpeg-version.env`-ben állítsd be az új verziót/címkét
   (`CFA4_FFMPEG_PREBUILT_TAG`), és futtasd a „CFA4 prebuilt FFmpeg” workflow-t (Actions → Run workflow):
   ez lefordítja mindkét Ubuntu-célra az archívumokat és a `.sha256` fájlokat, és közvetlenül ennek a
   tárolónak a kiadásába tölti fel őket. A feltöltéshez a CFA4-editorban kell a `CFA4_FFMPEG_RELEASE_TOKEN`
   titok (Contents: write ezen a tárolón); a már kiadott archívumot a workflow kihagyja.
2. Ellenőrizd a kiadás hash-eit, és írd be őket a `packaging/ffmpeg-version.env`-be
   (`CFA4_FFMPEG_PREBUILT_SHA256_UBUNTU_24_04`, `…_26_04`).
3. Frissítsd ebben a README-ben a táblázatot és a `SOURCE.md`-t az új címkével és hash-ekkel.

## Ellenőrzések

A `main` szabálysora (ruleset „CFA4-FFmpeg”) két ellenőrzést vár; mindkettőt a `.github/workflows/cfa4-required-checks.yml` adja
(CFA4-DEV-RULES-BEFEJEZES-001 FINAL 1.3, 5. szakasz):

| Ellenőrzés | Mikor fut | Mit néz |
|---|---|---|
| `cargo-check` | minden PR-on | Rust-kód nincs a tárolóban; ha egyszer lesz, `cargo check` fordítja. A workflow-kat az `actionlint` és a `zizmor` ellenőrzi. |
| `cfa4-full-validation` | PR-on csak a `cfa4-full-validation` címkével (a gazda teszi fel), kézi indításkor és `main`-pushkor; címke nélkül piros | A kiadás archívumainak GitHub-digestje és `.sha256` fájlja egyezik a CFA4-editor `packaging/ffmpeg-version.env` értékével; a `HOST` csomagjai telepíthetők; az archívumot a CFA4-editor saját `scripts/dev/fetch-ffmpeg.sh` (hash, felépítés, verzió, az `ffmpeg` futása) és `packaging/linux/stage-ffmpeg.sh` (licenc, licencfájlok, x264/x265 nélkül, függőségek) szkriptje elfogadja, és az `ffmpeg` mellett az `ffprobe` is elindul Ubuntu 24.04-en és 26.04-en; a `SOURCE.md` és ez a README a rögzített hash-eket írja. Az editor ellenőrzéseit nem másolja, hanem futtatja. |

Helyben, egy CFA4-editor-checkouttal: `scripts/ci/validate-release.sh docs <CFA4-editor>` és
`scripts/ci/validate-release.sh archive <CFA4-editor> <24.04|26.04>` (az utóbbi azonos Ubuntu-verziójú gépen).
