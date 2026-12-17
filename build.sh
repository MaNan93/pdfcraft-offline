#!/bin/bash
set -euo pipefail
dnf -y install git gcc gcc-c++ make cmake perl-core pkgconf-pkg-config tar gzip curl which findutils diffutils file binutils python3 mesa-dri-drivers mesa-libGL mesa-libEGL libglvnd-gles libX11 libXrandr libXcursor libXi libXinerama libxkbcommon-x11 fontconfig xorg-x11-server-Xvfb xorg-x11-utils dejavu-sans-fonts
test "$(getconf GNU_LIBC_VERSION)" = 'glibc 2.28'
curl --retry 4 -fsSL https://sh.rustup.rs -o rustup-init.sh
sh rustup-init.sh -y --profile minimal --default-toolchain 1.100.1
export PATH="$HOME/.cargo/bin:$PATH"
mkdir -p craft-fonts source pdfcraft-rocky8/{bin,lib/dri,share}
cat > pdfcraft-rocky8/pdfcraft <<'LAUNCHER'
#!/bin/bash
set -eu
base=$(cd -- "$(dirname -- "$(readlink -f -- "$0")")" && pwd -P)
export PDFCRAFT_RENDERER=${PDFCRAFT_RENDERER:-gl}
if [[ ${PDFCRAFT_SOFTWARE:-0} = 1 ]]; then
    export LIBGL_ALWAYS_SOFTWARE=1
    export LD_LIBRARY_PATH="$base/lib"
    export LIBGL_DRIVERS_PATH="$base/lib/dri"
    export __EGL_VENDOR_LIBRARY_FILENAMES="$base/share/glvnd/egl_vendor.d/50_mesa.json"
    export __GLX_VENDOR_LIBRARY_NAME=mesa
    if [[ -n ${DISPLAY:-} ]]; then unset WAYLAND_DISPLAY WAYLAND_SOCKET; fi
fi
exec "$base/bin/pdfcraft" "$@"
LAUNCHER
cat > pdfcraft-rocky8/pdfcraft-soft <<'LAUNCHER'
#!/bin/bash
export PDFCRAFT_SOFTWARE=1
exec "$(dirname -- "$(readlink -f -- "$0")")/pdfcraft" "$@"
LAUNCHER
chmod +x pdfcraft-rocky8/pdfcraft{,-soft}
curl --retry 4 -fsSL https://codeload.github.com/storytold/craft-fonts/tar.gz/b076417b5880bd4154bd22f00695b1d28c6bea83 | tar xz -C craft-fonts --strip-components=1
curl --retry 4 -fsSL https://codeload.github.com/storytold/pdfcraft/tar.gz/refs/tags/v0.23.1 | tar xz -C source --strip-components=1
export CRAFT_FONTS_DIR="$PWD/craft-fonts" CRAFT_FONTS_REQUIRED=1
export CARGO_PROFILE_RELEASE_LTO=false CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16 CARGO_PROFILE_RELEASE_OPT_LEVEL=2 CARGO_PROFILE_RELEASE_STRIP=symbols
export CARGO_NET_RETRY=5 CARGO_HTTP_TIMEOUT=180
cd source
sed -i 's/app.set_startup_update_check(!is_nightly());/app.set_startup_update_check(false); \/\/ Rocky 8 offline build/' apps/pdfcraft/src/main.rs
grep -F 'set_startup_update_check(false)' apps/pdfcraft/src/main.rs
cargo build --release --locked -j 3 -p pdfcraft -p pdfcraft-cli
cd ..
out="$PWD/pdfcraft-rocky8"
cp source/target/release/{pdfcraft,pdfcraft-cli} "$out/bin/"
ln -s bin/pdfcraft-cli "$out/pdfcraft-cli"
cp README.md "$out/"
cp -a /usr/share/{licenses,glvnd} "$out/share/"
mkdir -p "$out/share/doc/pdfcraft"
cp source/LICENSE* craft-fonts/ATTRIBUTION.md "$out/share/doc/pdfcraft/"
find craft-fonts/fonts -iname '*.txt' -exec cp --parents '{}' "$out/share/doc/pdfcraft/" \;
cp -L /usr/lib64/dri/swrast_dri.so "$out/lib/dri/"
for file in /usr/lib64/lib{X*,xcb*,xkbcommon*,GL*,EGL*,wayland*,glapi,xshmfence,fontconfig,freetype}.so.[0-9]*; do
  [[ -f "$file" && "$file" =~ \.so\.[0-9]+$ ]] || continue
  cp -L "$file" "$out/lib/"
done
ldd "$out"/lib/*.so.* "$out"/lib/dri/swrast_dri.so > linked.txt
if grep 'not found' linked.txt; then exit 1; fi
awk '$2 == "=>" && $3 ~ /^\// {print $3}' linked.txt | sort -u | while read -r file; do
  case "$(rpm -qf --qf '%{NAME}' "$file")" in glibc|libgcc) continue;; esac
  cp -L "$file" "$out/lib/"
done
for f in "$out"/bin/*; do
  ldd "$f"
  readelf -V "$f" | grep -oE 'GLIBC_[0-9.]+' | sort -Vu | tail -1
done
"$out/pdfcraft-cli" --help > help.txt
Xvfb :99 -screen 0 1280x900x24 -nolisten tcp &
server=$!
trap 'kill "$server" ${app:-} || true' EXIT
export DISPLAY=:99
sleep 2
"$out/pdfcraft-soft" >startup.log 2>&1 &
app=$!
for i in {1..30}; do
  sleep 1
  if xwininfo -root -tree | grep -i pdfcraft; then break; fi
  kill -0 "$app" || { cat startup.log; exit 1; }
done
xwininfo -root -tree | grep -i pdfcraft || { cat startup.log; exit 1; }
tar czf pdfcraft-rocky8.tar.gz pdfcraft-rocky8
sha256sum pdfcraft-rocky8.tar.gz > SHA256SUMS
