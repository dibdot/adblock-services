#!/bin/sh
# generate.sh - build plain domain lists per service from AdGuard's HostlistsRegistry
# Copyright (c) 2026 Dirk Brenken (dev@brenken.org)
# This is free software, licensed under the GNU General Public License v3.
#
# usage: generate.sh <upstream services dir> <output dir> [upstream commit]
# env:   AWK=<awk binary>, defaults to awk
#
# output:
#   <output dir>/services/<id>.txt  plain domains, sorted, deduplicated
#   <output dir>/services.index     id|name|group|count, one line per service
# skipped rules (modifiers, wildcards, regex, exceptions) are logged to stderr

LC_ALL=C
export LC_ALL

src="${1}"
dst="${2}"
rev="${3:-unknown}"

if [ ! -d "${src}" ] || [ -z "${dst}" ]; then
	printf '%s\n' "usage: ${0##*/} <upstream services dir> <output dir> [upstream commit]" >&2
	exit 1
fi

set -- "${src}"/*.yml
if [ ! -f "${1}" ]; then
	printf '%s\n' "::: no service definitions found in '${src}'" >&2
	exit 1
fi

tmp="$(mktemp -d)" || exit 1
trap 'rm -rf "${tmp}"' EXIT
mkdir -p "${tmp}/services"

# parse all yml files in one awk run
#
# shellcheck disable=SC2016,SC2086
${AWK:-awk} -v out="${tmp}/services" -v idx="${tmp}/index.raw" '
	function flush() {
		if (id == "") {
			return
		}
		if (cnt > 0) {
			close(out "/" id ".txt")
			printf "%s|%s|%s\n", id, name, group > idx
		} else {
			printf "::: %s: no usable rules, service skipped\n", id > "/dev/stderr"
		}
	}
	function unquote(s) {
		sub(/^[ \t]+/, "", s)
		sub(/[ \t\r]+$/, "", s)
		if (s ~ /^'\''.*'\''$/ || s ~ /^".*"$/) {
			s = substr(s, 2, length(s) - 2)
		}
		return s
	}
	FNR == 1 {
		flush()
		id = ""; name = ""; group = ""; cnt = 0; inrules = 0
		id = FILENAME
		sub(/^.*\//, "", id)
		sub(/\.yml$/, "", id)
	}
	/^[a-z_]+:/ {
		inrules = 0
		key = $0
		sub(/:.*$/, "", key)
		val = $0
		sub(/^[a-z_]+:/, "", val)
		val = unquote(val)
		if (key == "id" && val != id) {
			printf "::: %s: id mismatch (%s), using file name\n", id, val > "/dev/stderr"
		} else if (key == "name") {
			gsub(/\|/, "/", val)
			name = val
		} else if (key == "group") {
			group = val
		} else if (key == "rules") {
			inrules = 1
		}
		next
	}
	inrules && /^[ \t]*-[ \t]/ {
		rule = $0
		sub(/^[ \t]*-/, "", rule)
		rule = unquote(rule)
		dom = tolower(rule)
		# a plain NXDOMAIN rewrite is a regular block
		sub(/\$dnsrewrite=nxdomain;;$/, "", dom)
		# accept "||domain^", "|domain^" and "||domain" only, everything else is skipped
		if (dom ~ /^\|\|?[a-z0-9_.-]+\^?$/) {
			sub(/^\|+/, "", dom)
			sub(/\^$/, "", dom)
			# bare top-level domains are valid, e.g. "||youtube^"
			if (dom ~ /^[a-z0-9_-]+(\.[a-z0-9_-]+)*$/) {
				if (!((id, dom) in seen)) {
					seen[id, dom] = 1
					print dom > (out "/" id ".txt")
					cnt++
				}
				next
			}
		}
		printf "::: %s: skipped rule %s\n", id, rule > "/dev/stderr"
	}
	END {
		flush()
	}
' "$@" || exit 1

# sort lists, build the index with domain counts
#
{
	printf '%s\n' "# source: https://github.com/AdguardTeam/HostlistsRegistry (commit ${rev})"
	printf '%s\n' "# format: id|name|group|count"
	sort -t'|' -k1,1 "${tmp}/index.raw" | while IFS='|' read -r id name group; do
		sort -u -o "${tmp}/services/${id}.txt" "${tmp}/services/${id}.txt"
		cnt="$(wc -l < "${tmp}/services/${id}.txt")"
		printf '%s|%s|%s|%s\n' "${id}" "${name}" "${group}" "$((cnt))"
	done
} > "${tmp}/services.index" || exit 1

# replace the previous output, stale lists are removed
#
mkdir -p "${dst}" || exit 1
rm -rf "${dst}/services"
mv "${tmp}/services" "${dst}/services" && mv "${tmp}/services.index" "${dst}/services.index"
