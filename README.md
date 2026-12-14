# adblock-services

Plain domain lists per online service (TikTok, YouTube, Discord, …), generated daily from the service definitions in [AdguardTeam/HostlistsRegistry](https://github.com/AdguardTeam/HostlistsRegistry). The lists are meant to be consumed by the OpenWrt adblock package to block single services on demand, but they can be used by any DNS based blocker.

## Output

- `services.index`: one line per service in the format `id|name|group|count`, sorted by id. The header contains the upstream commit the lists were built from. The `id` is stable upstream and can be used as a configuration value.
- `services/<id>.txt`: plain domains, one per line, sorted and deduplicated. Every domain implies its subdomains.
- `skipped.log`: upstream rules that could not be converted to a plain domain.

## Conversion rules

Only rules that map 1:1 to a plain domain block are used: `||domain^`, `|domain^`, `||domain` and `||domain^$dnsrewrite=NXDOMAIN;;`. Bare top-level domains (e.g. `||youtube^`) are kept as-is. Rules with other modifiers (e.g. `$dnstype`, `$denyallow`), wildcards and regular expressions are skipped and listed in `skipped.log`. Exact host rules (`|domain^`) are converted to a regular domain block, i.e. they include subdomains. A service without any usable rule is omitted from the index.

## Local usage

`./generate.sh <upstream services dir> <output dir> [upstream commit]`

The script is POSIX sh and works with gawk, BusyBox awk and mawk. Set `AWK` to select a specific awk, e.g. `AWK='busybox awk' ./generate.sh …`.

## Limitations

DNS based blocking of a service is easy to bypass, e.g. via DoH/DoT or hardcoded IP addresses in apps. Redirect plain DNS to the router and block DoH (e.g. with banIP and the DoH-IP-blocklists) to get reliable results.

## License

GPL-3.0, see [LICENSE](LICENSE). The service definitions are taken from AdguardTeam/HostlistsRegistry, which is also licensed under GPL-3.0.
