#!/bin/sh
# Smoke-test the native Launch4j 3.50 x86-64 tools inside the release image.
set -eu

if [ "$#" -ne 1 ]; then
    echo "Usage: $0 /path/to/launch4j-3.50-workdir-linux64.jar" >&2
    exit 2
fi

workdir=$(mktemp -d)
trap 'rm -rf "$workdir"' EXIT
cp "$1" "$workdir/launch4j.jar"
cd "$workdir"
printf '%s\n' 'feebe83ab4fe43917eaa7dff272dee0ef3fa854bd68334434430e08e3a12f330  launch4j.jar' | sha256sum -c -
unzip -q launch4j.jar
cd launch4j-3.50-workdir-linux64
chmod +x bin/windres bin/ld

# Check resource compilation and linking, not just whether the loader starts.
printf '%s\n' '1 RCDATA { "Launch4j native tool smoke test" }' > test.rc
bin/windres --preprocessor=cat -J rc -O coff -F pe-i386 test.rc test.o
bin/ld -mi386pe --oformat pei-i386 --dynamicbase --nxcompat --no-seh --subsystem console -s \
    w32api/crt2.o head/consolehead.o head/head.o test.o \
    w32api/libmingw32.a w32api/libmingwex.a w32api/libgcc.a w32api/libmsvcrt.a \
    w32api/libmoldname.a w32api/libkernel32.a w32api/libuser32.a w32api/libadvapi32.a \
    w32api/libshell32.a -o test.exe
[ "$(dd if=test.exe bs=1 count=2 2>/dev/null)" = MZ ]
echo 'Launch4j native resource compilation and PE linking passed.'
