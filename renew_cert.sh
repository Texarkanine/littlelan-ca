#!/bin/sh

# Exit on any error
set -e

if [ -z "$DIR" ]; then
    echo "Usage: make renew DIR=<directory> [SITE=<recipient>]" >&2
    exit 1
fi
if [ ! -d "$DIR" ]; then
    echo "Error: Directory not found: $DIR" >&2
    exit 1
fi

ca_pem="$CADIR/${CANAME}CA.pem"
ca_key="$CADIR/${CANAME}CA.key"

if [ ! -f "$ca_pem" ]; then
    echo "CA certificate not found at $ca_pem" >&2
    exit 1
fi
if [ ! -f "$ca_key" ]; then
    echo "CA key not found at $ca_key" >&2
    exit 1
fi

dir="$DIR"
while [ "$dir" != "/" ] && [ "${dir%/}" != "$dir" ]; do
    dir="${dir%/}"
done
p="${dir%/}"

if [ -n "$SITE" ]; then
    site="${SITE%.crt}"
    rec="${site#"${CANAME}-"}"
    if [ -f "$p/$CANAME-$site.crt" ]; then
        crt="$p/$CANAME-$site.crt"
        csr="$p/$CANAME-$site.csr"
        ext="$p/$site.ext"
    elif [ "$rec" != "$site" ] && [ -f "$p/$site.crt" ] && [ ! -f "$p/$site.ext" ]; then
        crt="$p/$site.crt"
        csr="$p/$site.csr"
        ext="$p/$rec.ext"
    elif [ -f "$p/$site.crt" ]; then
        crt="$p/$site.crt"
        csr="$p/$site.csr"
        ext="$p/$site.ext"
    else
        echo "Error: Certificate for '$SITE' not found in $dir" >&2
        exit 1
    fi
else
    crts=0
    for f in "$p"/*.crt; do
        [ -f "$f" ] || continue
        crt="$f"
        crts=$((crts + 1))
    done
    if [ "$crts" -eq 0 ]; then
        echo "Error: No .crt file found in $dir" >&2
        exit 1
    elif [ "$crts" -gt 1 ]; then
        echo "Error: Multiple certificates found in $dir; specify SITE=<recipient>" >&2
        exit 1
    fi
    base=$(basename "$crt" .crt)
    rec="${base#"${CANAME}-"}"
    csr="$p/$base.csr"
    if [ "$rec" != "$base" ] && [ ! -f "$p/$base.ext" ]; then
        ext="$p/$rec.ext"
    else
        ext="$p/$base.ext"
    fi
fi

if [ ! -f "$csr" ]; then
    echo "Error: Certificate request not found at $csr" >&2
    exit 1
fi
if [ ! -f "$ext" ]; then
    echo "Error: Extension file not found at $ext" >&2
    exit 1
fi

retired="$crt.retired-$(date +%Y-%m-%d)"
if [ -e "$retired" ] || [ -L "$retired" ]; then
    echo "Error: Retired certificate already exists at $retired" >&2
    exit 1
fi

tmp="$crt.tmp"
rm -f "$tmp"
trap 'rm -f "$tmp"' EXIT
trap 'rm -f "$tmp"; exit 130' INT TERM

openssl x509 -req -days "$CERT_DAYS" -sha256 -CAcreateserial \
    -CA "$ca_pem" \
    -CAkey "$ca_key" \
    -in "$csr" \
    -extfile "$ext" \
    -out "$tmp"

if [ -e "$retired" ] || [ -L "$retired" ]; then
    echo "Error: Retired certificate already exists at $retired" >&2
    exit 1
fi

mv "$crt" "$retired"
mv "$tmp" "$crt"
echo "Retired previous certificate to $retired"
echo "Wrote renewed certificate to $crt"
