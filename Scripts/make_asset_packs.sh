#!/bin/zsh
# Builds the Apple-hosted asset packs for the downloadable images (everything except Carina,
# which ships inside the app). For each image this downloads NASA's best full-resolution file
# (lossless TIFF where NASA's JPEG is heavily compressed), slices it into tiles with
# make_tiles.py, writes an on-demand manifest, and packages <id>.aar.
#
# Usage:  Scripts/make_asset_packs.sh [output folder] [image id ...]
#         (default /Volumes/Sandisk/Builds/CarinaGlide/AssetPacks and every image; needs about
#         30 GB free on that drive and about 16 GB of memory for the largest images)
#
# Upload the resulting .aar files to App Store Connect (App > Asset Packs) before shipping a
# build that offers them. Pack IDs must match RomanImage IDs in the app; inside each pack the
# tiles live at Images/<id>/, which is where ImageLibrary looks for them.
set -euo pipefail

SCRIPTS=${0:A:h}
OUT=${1:-/Volumes/Sandisk/Builds/CarinaGlide/AssetPacks}
ONLY=(${@:2})
SOURCES=$OUT/sources
NASA=https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12
mkdir -p "$SOURCES" "$OUT/Images" "$OUT/manifests" "$OUT/tmp"
# ba-package stages copies in the temp folder; keep that off a nearly full internal disk.
export TMPDIR=$OUT/tmp

# id, NASA asset name, rendition (the largest lossless or near-lossless file NASA offers).
# "manifest.dzi" means the full resolution is only published as STScI's zoomable viewer, so the
# tiles are built from that viewer's Deep Zoom tiles instead of a single file.
IMAGES=(
  lmc      STScI-01M912A0QA0JKBN3A99GAVHWZQ 100.jpg
  fornax   STScI-01M90ZZTSTZEH4SZN6SVCJZVN4 100.jpg
  abell    STScI-01M8YEM6DKGDVYNZAXYC0F3DBX 100.jpg
  orion    STScI-01M912197P56F57W76FA1F75HH Full-Res-For-Print.tif
  milkyway STScI-01M8S7KHFSSGZG3Y26GBBRKDS8 manifest.dzi
)

for id asset rendition in $IMAGES; do
  if (( ${#ONLY} )) && (( ! ${ONLY[(Ie)$id]} )); then continue; fi
  tiles=$OUT/Images/$id
  if [[ $rendition == manifest.dzi ]]; then
    if [[ ! -s $tiles/${id}_overview.jpg ]]; then
      echo "Building $id from Deep Zoom tiles (resumable)..."
      rm -rf "$tiles"
      python3 -I "$SCRIPTS/make_tiles_from_deepzoom.py" "https://stsci-opo.org/$asset/manifest.dzi" \
        "$SOURCES/$id-deepzoom" "$tiles" "$id"
    fi
  else
  url="$NASA/$asset.jpg/jcr:content/renditions/$rendition"
  source=$SOURCES/$id.${rendition:e}
  # NASA's server may refuse a size-only request; then just trust an existing download.
  expected=$({ curl -sfIL "$url" || true; } | awk 'tolower($1)=="content-length:" {n=$2} END {print n+0}' | tr -d '\r')
  if [[ ! -s $source ]] || (( expected > 0 && $(stat -f %z "$source") != expected )); then
    echo "Downloading $id..."
    curl -fL --retry 5 -C - -o "$source" "$url"
  fi

  if [[ ! -s $tiles/${id}_overview.jpg ]]; then
    echo "Tiling $id..."
    rm -rf "$tiles"
    python3 -I "$SCRIPTS/make_tiles.py" "$source" "$tiles" "$id"
  fi
  fi

  manifest=$OUT/manifests/$id.json
  cat > "$manifest" <<EOF
{
  "assetPackID": "$id",
  "downloadPolicy": { "onDemand": {} },
  "fileSelectors": [ { "directory": "Images/$id" } ],
  "platforms": [ "iOS", "tvOS" ],
  "sourceRoot": ".."
}
EOF
  echo "Packaging $id..."
  rm -f "$OUT/$id.aar"  # ba-package won't overwrite
  (cd "$OUT" && xcrun ba-package "$manifest" -o "$OUT/$id.aar")
done

ls -l "$OUT"/*.aar
