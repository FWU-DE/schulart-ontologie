#!/usr/bin/env bash
# Builds the GitHub Pages site into public/:
#   public/            Widoco docs of the current main (latest)
#   public/X.Y.Z/      Widoco docs of every release tag (X.Y.Z or vX.Y.Z)
#                      plus the version currently prepared on main
#   public/docs/       mkdocs site
# Matches the w3id redirects https://w3id.org/schulart/X.Y.Z -> /X.Y.Z/
set -euo pipefail

WIDOCO_JAR=${WIDOCO_JAR:-widoco.jar}
OUT=$(realpath -m "${OUT:-public}")
ONTBASE=https://w3id.org/schulart
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

version_info() {
  grep -oP 'owl:versionInfo "\K[^"]+' "$1" | head -1
}

# widoco <ontology file> <target folder>
widoco() {
  local work="$TMP/widoco"
  rm -rf "$work"
  java -jar "$WIDOCO_JAR" -ontFile "$1" -outFolder "$work" -uniteSections -includeAnnotationProperties -lang en-de -getOntologyMetadata -noPlaceHolderText -rewriteAll -webVowl
  mkdir -p "$2"
  cp -r "$work"/doc/. "$2"/
  cp "$2/index-en.html" "$2/index.html"
  echo -e "\n img { max-width:1000px }" >> "$2/resources/extra.css"
}

rm -rf "$OUT"
mkdir -p "$OUT"

# Released versions from tags
for tag in $(git tag -l | grep -E '^v?[0-9]+\.[0-9]+\.[0-9]+$'); do
  version=${tag#v}
  ttl="$TMP/sa-$version.ttl"
  git show "$tag:sa.ttl" > "$ttl"

  # Tag v1.0.1 was created without updating the version annotations in sa.ttl
  if [ "$tag" = "v1.0.1" ] && [ "$(version_info "$ttl")" = "1.0.0" ]; then
    sed -i \
      -e "s#owl:versionIRI <$ONTBASE/1.0.0> ;#owl:versionIRI <$ONTBASE/1.0.1> ;\n                              owl:priorVersion <$ONTBASE/1.0.0> ;#" \
      -e 's#owl:versionInfo "1.0.0"#owl:versionInfo "1.0.1"#' \
      -e 's#Version 1.0.0,#Version 1.0.1,#' \
      "$ttl"
  fi

  if [ "$(version_info "$ttl")" != "$version" ]; then
    echo "Tag $tag: owl:versionInfo in sa.ttl is '$(version_info "$ttl")', expected '$version'" >&2
    exit 1
  fi

  echo "Building $version from tag $tag"
  widoco "$ttl" "$OUT/$version"
done

# Current main: latest at the root, and its version folder
# (overwrites the tag build if main still carries the released version)
version=$(version_info sa.ttl)
echo "Building $version from main"
widoco sa.ttl "$OUT/$version"
cp -r "$OUT/$version"/. "$OUT"/

pip install --quiet mkdocs
mkdocs build -f mkdocs.yaml -d "$OUT/docs"

ls "$OUT"
