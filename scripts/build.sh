#!/usr/bin/env bash
# Builds a Jitendex .hoshi container and everything published alongside it.
# Everything the workflow does, so this is the thing to run locally when CI breaks.
#
#   scripts/build.sh 2026.08.11.0
#
# Expects hoshidicts-cli at ./build/hoshidicts-cli (override with CLI=).
# Set REUSE_ARCHIVE=1 to keep an already downloaded work/jitendex-yomitan.zip.
set -euo pipefail

tag=${1:?usage: scripts/build.sh <upstream-tag>}
cli=${CLI:-./build/hoshidicts-cli}
upstream_repo=${UPSTREAM_REPO:-stephenmk/stephenmk.github.io}
expected_payload_version=${EXPECTED_PAYLOAD_VERSION:-4}

rm -rf out
mkdir -p work out

if [ -n "${REUSE_ARCHIVE:-}" ] && [ -f work/jitendex-yomitan.zip ]; then
  echo "reusing work/jitendex-yomitan.zip"
else
  rm -rf work
  mkdir -p work
  gh release download "$tag" --repo "$upstream_repo" \
    --pattern jitendex-yomitan.zip --dir work --clobber
fi

"$cli" import work/jitendex-yomitan.zip | tee out/import.txt

# the import directory is found rather than derived: the title is "Jitendex.org [2026-08-11]",
# spaces and brackets included. requiring exactly one directory keeps that honest.
mapfile -t imported < <(find work -mindepth 1 -maxdepth 1 -type d)
if [ "${#imported[@]}" -ne 1 ]; then
  echo "expected exactly one imported directory under work/, found ${#imported[@]}" >&2
  exit 1
fi

"$cli" pack "${imported[0]}" out/jitendex.hoshi
"$cli" verify out/jitendex.hoshi | tee out/verify.txt

# a silent format change would otherwise ship a container older engines cannot read
if ! grep -qx "payload_version: ${expected_payload_version}" out/verify.txt; then
  echo "expected payload version ${expected_payload_version}, see out/verify.txt" >&2
  exit 1
fi

zstd -19 -T0 -f out/jitendex.hoshi -o out/jitendex.hoshi.zst
(cd out && sha256sum jitendex.hoshi jitendex.hoshi.zst > SHA256SUMS)

field() { awk -F': ' -v key="$1" '$1 == key { print $2; exit }' "$2"; }
checksum() { awk -v name="$1" '$2 == name { print $1; exit }' out/SHA256SUMS; }

hoshidicts_tag=$(git -C hoshidicts describe --tags --always)
payload_version=$(field payload_version out/verify.txt)
terms=$(field term_count out/import.txt)
media=$(field media_count out/import.txt)
size=$(wc -c < out/jitendex.hoshi)
zst_size=$(wc -c < out/jitendex.hoshi.zst)

jq -n \
  --arg upstream_tag "$tag" \
  --arg hoshidicts_tag "$hoshidicts_tag" \
  --argjson payload_version "$payload_version" \
  --argjson terms "$terms" \
  --argjson media "$media" \
  --argjson size "$size" \
  --arg sha256 "$(checksum jitendex.hoshi)" \
  --argjson zst_size "$zst_size" \
  --arg zst_sha256 "$(checksum jitendex.hoshi.zst)" \
  '{$upstream_tag, $hoshidicts_tag, $payload_version, kind: "term", $terms, $media, $size, $sha256,
    $zst_size, $zst_sha256}' > out/manifest.json

cat > out/notes.md <<NOTES
[Jitendex](https://jitendex.org) \`${tag}\` as a single-file \`.hoshi\` container, ready to
map and query with no import step.

| | |
| --- | --- |
| upstream release | [\`${tag}\`](https://github.com/${upstream_repo}/releases/tag/${tag}) |
| hoshidicts | \`${hoshidicts_tag}\` |
| payload version | ${payload_version} |
| terms | ${terms} |
| media files | ${media} |
| \`jitendex.hoshi\` | ${size} bytes |
| \`jitendex.hoshi.zst\` | ${zst_size} bytes |

\`\`\`
curl -LO https://github.com/${GITHUB_REPOSITORY:-bee-san/jitendex-hoshi}/releases/latest/download/jitendex.hoshi.zst
zstd -d jitendex.hoshi.zst
\`\`\`

A client should gate on \`payload_version\` from \`manifest.json\`: reading a payload v4
container needs an engine with trained zstd dictionaries. Checksums are in \`SHA256SUMS\`,
and \`hoshidicts-cli verify jitendex.hoshi\` rechecks every section.

Dictionary data is Jitendex, built from JMdict, and is licensed
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). This artifact is a format
conversion of \`jitendex-yomitan.zip\` and carries the same license. See
[NOTICE.md](https://github.com/${GITHUB_REPOSITORY:-bee-san/jitendex-hoshi}/blob/main/NOTICE.md).
NOTES

echo
echo "wrote:"
ls -l out
