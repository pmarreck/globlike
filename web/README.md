# Building the interactive guide

Edit the Elm application, CSS, and template in this directory. The generator
takes its first pattern from the root README and its C instructions from
`docs/c-api.md`. It runs all presets with the compiled Zig engine. The page
embeds that engine, the optimized Elm program and the license notices.

From the repository root, regenerate the files served from `yolo:/docs`
and run the browser checks with Node and Chromium on PATH.

```sh
nix build .#pages -o zig-out/pages
for file in README.html icon.png preview.png; do
  cat "zig-out/pages/$file" > "docs/$file"
done
./test
node web/browser.mjs
```

Pass the published README.html URL as the first argument to test the live
page. Screenshots go to `zig-out/pages-qa/`.
