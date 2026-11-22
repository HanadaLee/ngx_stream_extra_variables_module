#!/usr/bin/env bash

set -euo pipefail

nginx_source="$(cd "${1:?Usage: apply-nginx-patches.sh <nginx-source>}" && pwd)"
module_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

while read -r feature header patch_file; do
    if grep -Fqx "#if ($feature)" "$nginx_source/$header"; then
        patch --dry-run --silent --force --reverse --fuzz=0 -d "$nginx_source" -p1 \
            < "$module_root/patches/$patch_file"
        continue
    fi

    patch --dry-run --silent --batch --forward --fuzz=0 -d "$nginx_source" -p1 \
        < "$module_root/patches/$patch_file"
    patch --batch --forward --fuzz=0 -d "$nginx_source" -p1 \
        < "$module_root/patches/$patch_file"
done < "$module_root/patches/series"
