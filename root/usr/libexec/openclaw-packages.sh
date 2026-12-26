#!/bin/sh
# .run 安装器在解包前也需要这些函数，构建时内嵌同一份实现。
oc_package_manager() {
	# 部分固件同时提供兼容命令。按实际数据库选择，不能仅凭 OpenWrt 版本判断。
	if command -v apk >/dev/null 2>&1 && { [ -f /etc/apk/world ] || ! command -v opkg >/dev/null 2>&1; }; then
		echo apk
	elif command -v opkg >/dev/null 2>&1; then
		echo opkg
	else
		echo "找不到 opkg 或 apk，无法检查系统依赖。请检查固件和 PATH。" >&2
		return 1
	fi
}

oc_missing_packages() {
	local manager="$1" dep installed
	shift
	if [ "$manager" = opkg ]; then
		# 只读一次本地清单。查询失败不能当作所有依赖都没安装。
		if ! installed=$(opkg list-installed) || [ -z "$installed" ]; then
			echo "opkg 无法读取已安装列表，请检查软件包数据库。" >&2
			return 1
		fi
		printf '%s\n' "$installed" | awk -v deps="$*" '
			{ have[$1] = 1 }
			END {
				n = split(deps, names, " ")
				for (i = 1; i <= n; i++) if (!(names[i] in have)) print names[i]
			}'
	else
		for dep in "$@"; do
			apk info -e "$dep" >/dev/null || echo "$dep"
		done
	fi
}

oc_install_packages() {
	local manager missing
	manager=$(oc_package_manager) || return 1
	missing=$(oc_missing_packages "$manager" "$@") || return 1
	if [ -z "$missing" ]; then
		echo "系统依赖已满足 ($manager)"
		return 0
	fi
	# 只传入调用方列出的固定包名。索引更新失败时，仍可使用已有缓存。
	set -- $missing
	echo "使用 $manager 安装缺少的依赖：$*"
	"$manager" update >/dev/null || echo "软件源索引更新失败，将尝试使用本地索引。" >&2
	if [ "$manager" = apk ]; then
		apk add "$@" || return 1
	else
		opkg install "$@" || return 1
	fi
	missing=$(oc_missing_packages "$manager" "$@") || return 1
	if [ -n "$missing" ]; then
		set -- $missing
		echo "以下依赖仍未安装：$*" >&2
		return 1
	fi
}
