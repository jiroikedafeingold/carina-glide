#!/bin/zsh
# Builds the Apple-hosted asset packs for the downloadable images (everything except Carina,
# which ships inside the app). For each image this downloads NASA's full-resolution JPEG, slices
# it into tiles with make_tiles.py, writes an on-demand manifest, and packages <id>.aar.
#
# Usage:  Scripts/make_asset_packs.sh [output folder]
#         (default /Volumes/Sandisk/Builds/CarinaGlide/AssetPacks; needs about 7 GB free)
#
# Upload the resulting .aar files to App Store Connect (App > Asset Packs) before shipping a
# build that offers them. Pack IDs must match RomanImage IDs in the app; inside each pack the
# tiles live at Images/<id>/, which is where ImageLibrary looks for them.
set -euo pipefail

SCRIPTS=${0:A:h}
OUT=${1:-/Volumes/Sandisk/Builds/CarinaGlide/AssetPacks}
SOURCES=$OUT/sources
NASA=https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12
mkdir -p "$SOURCES" "$OUT/Images" "$OUT/manifests" "$OUT/tmp"
# ba-package stages copies in the temp folder; keep that off a nearly full internal disk.
export TMPDIR=$OUT/tmp

# id, NASA asset name
IMAGES=(
  lmc    STScI-01M912A0QA0JKBN3A99GAVHWZQ
  fornax STScI-01M90ZZTSTZEH4SZN6SVCJZVN4
  abell  STScI-01M8YEM6DKGDVYNZAXYC0F3DBX
)

for id asset in $IMAGES; do
  source=$SOURCES/$id.jpg
  if [[ ! -s $source ]]; then
    echo "Downloading $id..."
    curl -fL --retry 5 -C - -o "$source" "$NASA/$asset.jpg/jcr:content/renditions/100.jpg"
  fi

  tiles=$OUT/Images/$id
  if [[ ! -s $tiles/${id}_overview.jpg ]]; then
    echo "Tiling $id..."
    rm -rf "$tiles"
    python3 -I "$SCRIPTS/make_tiles.py" "$source" "$tiles" "$id"
  fi

  manifest=$OUT/manifests/$id.json
  cat > "$manifest" <<EOF
{
  "assetPackID": "$id",
  "downloadPolicy": { "onDemand": {} },
  "fileSelectors": [ { "directory": "Images/$id" } ],
  "platforms": [ "iOS", "visionOS" ],
  "sourceRoot": ".."
}
EOF
  echo "Packaging $id..."
  (cd "$OUT" && xcrun ba-package "$manifest" -o "$OUT/$id.aar")
done

ls -l "$OUT"/*.aar
