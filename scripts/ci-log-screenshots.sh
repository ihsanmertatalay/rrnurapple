#!/bin/bash
# Ekran görüntülerini küçültüp iş günlüğüne base64 olarak yazar (yapıt indirilemeyen ortamlardan
# görüntülere bakabilmek için). Çıktı: "NRSHOT-BEGIN <ad>" … "NRSHOT-END" arasında base64 satırları.
set -euo pipefail

DIR="${1:-ci-output}"
WIDTH="${2:-560}"
TMP=$(mktemp -d)
find "$DIR" -name '*.png' | sort | while read -r FILE; do
  NAME="$(basename "$(dirname "$FILE")")-$(basename "$FILE" .png)"
  sips -s format jpeg -s formatOptions 55 --resampleWidth "$WIDTH" "$FILE" --out "$TMP/$NAME.jpg" >/dev/null
  SIZE=$(sips -g pixelWidth -g pixelHeight "$FILE" | awk '/pixel/ {printf "%s ", $2}')
  echo "NRSHOT-BEGIN $NAME $SIZE"
  base64 -b 120 -i "$TMP/$NAME.jpg"
  echo "NRSHOT-END"
done
