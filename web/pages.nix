{ pkgs, zig, wasm, guide, source }:
pkgs.runCommand "globlike-pages" {
  nativeBuildInputs = [ pkgs.wabt pkgs.nodejs pkgs.librsvg pkgs.dejavu_fonts pkgs.fontconfig pkgs.gnutar pkgs.gzip pkgs.xz ];
  strictDeps = true;
} ''
  export HOME=$TMPDIR
  tar xJOf '${zig.src}' --wildcards --no-wildcards-match-slash '*/LICENSE' > zig.txt
  cat ${zig}/lib/libc/wasi/LICENSE* ${zig}/lib/libc/musl/COPYRIGHT >> zig.txt
  # WASI libc brings in host hooks via its startup and panic paths. Drop
  # the command entry point and replace those imports in index order with
  # same-signature traps. No syscall can silently succeed in the browser.
  set -o pipefail
  wasm2wat ${wasm}/bin/matcher.wasm |
    sed -E '/^  \(export "_start" /d; s/^  \(import "wasi_snapshot_preview1" "[^"]+" (\(func .*\))\)\)$/  \1 unreachable)/' |
    wat2wasm - -o "$TMPDIR/engine.wasm"
  mkdir "$out"
  cd ${source}
  export FONTCONFIG_FILE=${pkgs.makeFontsConf { fontDirectories = [ pkgs.dejavu_fonts ]; }}
  rsvg-convert web/preview.svg > "$out/preview.png"
  rsvg-convert -w 180 web/icon.svg > "$out/icon.png"
  node web/generate.mjs "$out" ${wasm} "$TMPDIR" ${guide}
''
