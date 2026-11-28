#!/bin/bash
set -e

if [ $# -eq 0 ]; then
    echo "ERROR: No Flatpak package IDs provided."
    echo "Usage: docker run ... <pkg1> <pkg2> ..."
    exit 1
fi

mkdir -p /output

# دالة لجلب قائمة بكل الحزم المثبتة حالياً
list_refs() {
    flatpak list --columns=ref 2>/dev/null | sed 's/[[:space:]]*$//' | sort
}

for PKG in "$@"; do
    echo ""
    echo "========================================"
    echo "Processing: $PKG"
    echo "========================================"

    # 1) نسجل الحالة قبل التثبيت
    BEFORE=$(list_refs)

    # 2) نثبت الحزمة (مع تبعياتها)
    flatpak install -y --noninteractive flathub "$PKG"

    # 3) نسجل الحالة بعد التثبيت
    AFTER=$(list_refs)

    # 4) نستخرج الحزم الجديدة التي ظهرت فقط
    NEW_REFS=$(comm -13 <(echo "$BEFORE") <(echo "$AFTER") | grep -v '^$')

    if [ -z "$NEW_REFS" ]; then
        echo "WARNING: No new refs detected for $PKG"
        continue
    fi

    echo ""
    echo "New refs installed by $PKG:"
    echo "$NEW_REFS" | sed 's/^/  - /'
    echo ""

    # 5) لكل حزمة جديدة، نصنع ملف .flatpak ونضغطه في ZIP منفصل
    while IFS= read -r REF; do
        [ -z "$REF" ] && continue

        SAFE=$(echo "$REF" | tr '/' '-')
        WORKDIR="/tmp/pkg-export-$SAFE"
        rm -rf "$WORKDIR"
        mkdir -p "$WORKDIR"

        echo "Bundling: $REF"
        if flatpak build-bundle "$WORKDIR" "$WORKDIR/${SAFE}.flatpak" "$REF"; then
            cd "$WORKDIR"
            zip -q "/output/${SAFE}.zip" "${SAFE}.flatpak"
            cd - > /dev/null
            echo "  -> /output/${SAFE}.zip"
        else
            echo "  !! Failed to bundle $REF"
        fi

        rm -rf "$WORKDIR"
    done <<< "$NEW_REFS"
done

echo ""
echo "=== Done. Output files: ==="
ls -lh /output/ 2>/dev/null || true
