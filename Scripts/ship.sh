#!/bin/zsh
# Ships Carina Glide once the app record and App Privacy answers exist (see fastlane/SUBMISSION.md):
# configures pricing/availability/rights/age rating/TestFlight, uploads a build to TestFlight,
# uploads the listing and screenshots, then submits the version for review.
set -euo pipefail
cd "$(dirname "$0")/.."
source ~/Projects/AppStoreConnect/credentials.env
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
# xcode-select may point at the Command Line Tools; fastlane needs the full Xcode.
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
VERSION=$(grep -o '"MARKETING_VERSION": "[^"]*"' "Carina Explorer.xcodeproj/project.xcproj" | head -1 | cut -d'"' -f4)
echo "== Carina Glide $VERSION =="
python3 -I Scripts/app_store_setup.py configure
fastlane beta
fastlane metadata version:"$VERSION"
python3 -I Scripts/app_store_setup.py duo
python3 -I Scripts/app_store_setup.py submit
