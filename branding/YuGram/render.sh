#!/usr/bin/env bash
# Rebuild icon assets from the original vector using Inkscape, ImageMagick 7 and Node.js.
set -euo pipefail
cd "$(dirname "$0")/../.."
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
source_icon=branding/YuGram/YuGram.svg
app=Telegram/Telegram-iOS
layers=$app/Telegram.icon/Assets
images=$app/Icons.xcassets/YuGramIcon.imageset
mkdir -p "$images" "$layers"

# The two layers move independently in Icon Composer. Keep the outer edges square.
for part in background airplane; do
  inkscape "$source_icon" --export-id="$part" --export-id-only --export-area-page --export-filename="$temp/$part.png"
done
magick "$temp/background.png" -strip "PNG24:$layers/Background.png"
magick "$temp/airplane.png" -strip "PNG32:$layers/Airplane.png"
magick "$temp/background.png" "$temp/airplane.png" -composite -strip "PNG24:$temp/BlueIcon.png"

# Use the same artwork with a transparent mask when shown inside the app.
magick -size 1024x1024 xc:none -fill white -draw 'roundrectangle 0,0 1023,1023 224,224' "$temp/mask.png"
for scale in 1 2 3; do
  magick "$temp/BlueIcon.png" "$temp/mask.png" -compose CopyOpacity -composite \
    -resize "$((96 * scale))" -strip "PNG32:$images/YuGramIcon@${scale}x.png"
done

# Intro draws the background and moving glyph as two separate GL textures.
magick "$temp/background.png" "$temp/mask.png" -compose CopyOpacity -composite \
  -resize 296 -strip "PNG32:$app/Resources/intro/telegram_sphere@2x.png"
magick "$temp/airplane.png" -resize 296 -strip "PNG32:$app/Resources/intro/telegram_plane1@2x.png"

# Keep all existing alternate-icon IDs and pixel sizes (including iPad and notification icons).
while read -r variant top middle bottom north east; do
  sed -e "s/#1c99ff/#$top/g" -e "s/#4440e9/#$middle/g" -e "s/#170b61/#$bottom/g" \
    -e "s/#04ebff/#$north/g" -e "s/#9651ff/#$east/g" -e "s/#28bfff/#$top/g" \
    -e "s/#4e00fd/#$bottom/g" "$source_icon" > "$temp/$variant.svg"
  inkscape "$temp/$variant.svg" --export-width=512 --export-filename="$temp/$variant.png"
done <<'PALETTES'
BlackIcon 454665 10162b 080818 494e80 372474
BlueClassicIcon 18beff 1686eb 0378d1 65ceff 0562bb
BlackClassicIcon 525961 2c3037 0c0e15 6a6c7a 313347
BlueFilledIcon 2341ee 2341ee 2341ee 2341ee 2341ee
BlackFilledIcon 080810 080810 080810 080810 080810
WhiteFilledIcon c3e1ff 86b4de 5689d1 c3e1ff 8190ff
New1 ff734e ec3d72 7a167b ffcd53 c738be
New2 02b0c1 00aeac 0056b5 1ad5cf 146bdc
Premium 8035fc ef49b0 702cc2 e444c3 fb9c64
PremiumTurbo ff4046 961bf3 4320ca ff9653 db0ff8
PremiumBlack 261f39 09080f 171431 955eae c8609c
PALETTES
for directory in "$app"/*.alticon; do
  variant=$(basename "$directory" .alticon)
  for file in "$directory"/*.png; do
    size=$(magick identify -ping -format '%wx%h' "$file")
    magick "$temp/$variant.png" -resize "$size" -strip "PNG24:$file"
  done
done

# QR Studio uses the same transparent glyph for static exports and a Lottie loop in motion.
sed 's/width="1024" height="1024"/width="96" height="96"/' "$source_icon" > "$temp/qr.svg"
SOURCE_DATE_EPOCH=0 inkscape "$temp/qr.svg" --export-id=airplane --export-id-only --export-area-page \
  --export-filename=submodules/TelegramUI/Images.xcassets/Share/QrPlaneIcon.imageset/ic_qrlogo.pdf
node branding/YuGram/qr.mjs
