#!/bin/sh
# 新安装和升级需要在下载前检查实际分区，不能在空间不足时替换 Node 或停服务。
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
env_file=root/usr/bin/openclaw-env
. root/usr/libexec/openclaw-paths.sh
awk '/^oc_check_core_space\(\) \{/,/^}/; /^do_upgrade\(\) \{/,/^}/' "$env_file" > "$work/space.sh"
. "$work/space.sh"
log_warn() { echo "$*"; }
log_error() { echo "$*"; }
OC_INSTALL_PATH="$work/volume/openclaw"
mkdir -p "$work/volume"
df() {
	[ "$1" = -Pk ] && [ "$2" = "$work/volume" ] || return 1
	echo "overlayfs:/overlay 1468672 1154152 $free 79% /"
}
upgrade_openclaw() { touch "$work/ran"; }
free=314520
if (do_upgrade) > "$work/log"; then echo "低空间升级应被拦截"; exit 1; fi
[ ! -f "$work/ran" ]
grep -Fq '307 MiB' "$work/log"
free=1048576
(do_upgrade)
[ -f "$work/ran" ]
if oc_check_core_space 2048 > /dev/null; then echo "初装应保留 2 GiB"; exit 1; fi
free=2097152
oc_check_core_space 2048
free=unknown
oc_check_core_space 2048 > "$work/log"
grep -Fq '无法读取' "$work/log"
# 初装保护仅在预放置、修复分支返回之后启用。
awk '/^do_setup\(\)/,/^}/' "$env_file" | awk '/oc_check_core_space 2048/ {space=NR} /probe_install_root/ {probe=NR} /download_node /{download=NR} END{exit !(space && space<probe && probe<download)}'
# 版本查询、状态查询不能写入 /opt。探针报只读或空间不足时不尝试挂载。
grep -Fq 'setup|setup-offline|upgrade|node) _oc_fix_opt' "$env_file"
if grep -q '^_oc_fix_opt$' "$env_file"; then exit 1; fi
mkdir -p "$work/opt" "$work/overlay/upper/opt"
awk '/^_oc_fix_opt\(\) \{/,/^}/' root/usr/libexec/openclaw-paths.sh | sed "s|/opt|$work/opt|g; s|/overlay/upper$work/opt|$work/overlay/upper/opt|g" > "$work/probe.sh"
. "$work/probe.sh"
OC_BASE_PATH="$work/opt"
mount() { touch "$work/mounted"; }
mkdir() { [ "$1" != -p ] || return 0; echo "$cause" >&2; return 1; }
for cause in 'No space left on device' 'Read-only file system' 'Permission denied'; do
	if _oc_fix_opt > /dev/null 2>&1 || [ -e "$work/mounted" ]; then exit 1; fi
done
cause='Directory not empty'
_oc_fix_opt
[ -f "$work/mounted" ]
echo ok
