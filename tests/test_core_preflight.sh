#!/bin/sh
# 大包预检只提取清单与两份脚本，使用固定大小的缓冲区计算摘要。
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
awk '/^oc_stage_manifest\(\) \{/,/^}/' root/usr/bin/openclaw-env > "$work/stage.sh"
. "$work/stage.sh"
mkdir -p "$work/package/scripts" "$work/package/dist"
cp tests/fixtures/openclaw-2026.9.1-package.json "$work/package/package.json"
for f in preinstall-package-manager-warning.mjs postinstall-bundled-plugins.mjs other.mjs; do
	echo "throw Error('do not execute')" > "$work/package/scripts/$f"
done
dd if=/dev/zero of="$work/package/dist/unused" bs=1024 count=512 2>/dev/null
pack() { (cd "$work" && COPYFILE_DISABLE=1 tar czf example.tgz package); }
pack
OC_TARGET_VERIFIED=verified
oc_stage_manifest "$work/example.tgz" "$work/extracted"
[ "$(find "$work/extracted" -type f | wc -l)" -eq 3 ]
[ ! -e "$work/extracted/package/dist" ] && [ ! -e "$work/extracted/package/scripts/other.mjs" ] || exit 1
node root/usr/share/openclaw/openclaw-package-contract.js validate-manifest "$work/extracted/package/package.json" 2026.9.1
rm "$work/package/scripts/preinstall-package-manager-warning.mjs"
pack
if oc_stage_manifest "$work/example.tgz" "$work/incomplete"; then echo "缺失必需脚本必须失败"; exit 1; fi
OC_TARGET_VERIFIED=unverified
rm "$work/package/scripts/postinstall-bundled-plugins.mjs"
echo '{}' > "$work/package/package.json"
pack
oc_stage_manifest "$work/example.tgz" "$work/no-scripts"
cmp "$work/package/package.json" "$work/no-scripts/package/package.json"
# 大小特意跨过 128 KiB 边界，不足一块时只能计入真实字节数。
printf 'last' >> "$work/package/dist/unused"
node - "$work/package/dist/unused" <<'JS'
const fs = require('node:fs'), crypto = require('node:crypto'), assert = require('node:assert/strict');
const {computeIntegrity} = require('./root/usr/share/openclaw/openclaw-package-contract.js');
const f = process.argv[2], read = fs.readFileSync;
const expected = 'sha512-' + crypto.createHash('sha512').update(read(f)).digest('base64');
fs.readFileSync = (file, ...args) => {
  assert.notEqual(file, f, '不得一次读取整个核心归档');
  return read(file, ...args);
};
assert.equal(computeIntegrity(f), expected);
JS
echo ok
