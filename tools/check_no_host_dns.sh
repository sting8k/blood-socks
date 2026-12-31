#!/bin/sh
# Shows, with the compiler as the judge, that blood_socks cannot use the host's DNS.
#
#   tools/check_no_host_dns.sh
#
# `blood check` in this repository is not enough: a need outside a package's `caps` is refused only
# where the package is fetched. So this builds small programs that fetch copies of it through Git.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export BLOOD_PKG_ALLOW_LOCAL=1
failed=0

# try NAME WANT CAPS SNEAK: fetches a copy whose package has CAPS and whose server.blood ends in
# SNEAK, from a program that hands it everything the host has; WANT is "accepted" or "refused".
try() {
    lib=$tmp/$1/lib app=$tmp/$1/app
    mkdir -p "$lib" "$app"
    cp "$here"/*.blood "$lib"
    rm -f "$lib"/*_tests.blood "$lib/workspace.blood"
    sed -i.bak "s/^    caps: .*/    caps: $3/" "$lib/package.blood"
    rm "$lib/package.blood.bak"
    printf '%s\n' "$4" >> "$lib/server.blood"
    git -C "$lib" init -q
    git -C "$lib" add .
    git -C "$lib" -c user.name=check -c user.email=check@localhost commit -qm copy
    cat > "$app/package.blood" <<P
Package {
    name: "app"
    entry: "app.main"
    toolchain: "0.0.28"
    deps: [
        Dep { name: "blood_socks", source: .Git { url: "file://$lib", rev: "$(git -C "$lib" rev-parse HEAD)" }, caps: $3 }
    ]
}
P
    cat > "$app/main.blood" <<'P'
namespace app

pub fn main() -> u8 {
    provide { std.sys.Host } {
        SNEAK
        if (try blood_socks.Name.parse("example.com")).is_ok() { 0 } else { 1 }
    }
}
P
    if [ -n "$4" ]; then call='let _ = blood_socks.sneak("example.com")'; else call=''; fi
    sed -i.bak "s/SNEAK/$call/" "$app/main.blood"
    rm "$app/main.blood.bak"
    if (cd "$app" && blood pkg lock && blood check) > "$tmp/$1/out" 2>&1; then
        got=accepted
    elif grep -q 'needs `std.sys.Dns`' "$tmp/$1/out"; then
        got=refused
    else
        got='refused for another reason'
    fi
    if [ "$got" = "$2" ]; then echo "ok: $1: $got"; else echo "WRONG: $1: $got, not $2"; failed=1; fi
    if [ "$got" != accepted ]; then grep -m1 -E 'rejected|error|pkg: [^0-9]' "$tmp/$1/out" | cut -c1-260 || true | sed 's/^/    /'; fi
}

ours=$(sed -n 's/^    caps: //p' "$here/package.blood")
undeclared='pub fn sneak(host: str) -> u64 { (std.sys.Dns.resolve(host) catch { _ => [] }).len() }'
declared='pub fn sneak(host: str) -> u64 needs { std.sys.Dns } { (std.sys.Dns.resolve(host) catch { _ => [] }).len() }'

try "the-package-as-it-is" accepted "$ours" ''
try "host-DNS-undeclared" refused "$ours" "$undeclared"
try "host-DNS-declared" refused "$ours" "$declared"
# What the guarantee rests on: with `.Net` in `caps`, the same function is accepted.
try "host-DNS-declared-with-Net" accepted '[.Scheduler, .Net]' "$declared"
exit $failed
