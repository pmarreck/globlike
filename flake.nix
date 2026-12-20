{
	description = "Portable glob patterns with inline PCRE2 excerpts";
	inputs = {
		elm-nixpkgs.url = "github:NixOS/nixpkgs/2786a2a72088ecf32aea5b3ec52099e6a7cff78f";
		nixpkgs.url = "github:NixOS/nixpkgs/6dedf69f94d03cbe7bdde106f2d4c23ae2a853bf";
		zig-overlay = {
			url = "github:mitchellh/zig-overlay/5b4b89d060609b448df810bc55f04d003089237a";
			inputs.nixpkgs.follows = "nixpkgs";
		};
	};
	outputs = { self, elm-nixpkgs, nixpkgs, zig-overlay }:
		let
			systems = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
			forSystems = nixpkgs.lib.genAttrs systems;
			package = system: checked: make system checked false;
			make = system: checked: demo:
				let
					pkgs = nixpkgs.legacyPackages.${system};
					zig = zig-overlay.packages.${system}."0.16.0";
					src = pkgs.lib.fileset.toSource { root = ./.; fileset = pkgs.lib.fileset.unions [ ./src ./include ./examples ./tests ./build.zig ./build.zig.zon ./LICENSE ./PCRE2-LICENSE.md ]; };
					zigDeps = pkgs.stdenv.mkDerivation {
						pname = "globlike-zig-deps";
						version = "0.4.0";
						inherit src;
						nativeBuildInputs = [ zig pkgs.git pkgs.cacert ];
						outputHashMode = "recursive";
						outputHashAlgo = "sha256";
						outputHash = "sha256-9jIuIiF4OTst7QTJxEEhDF5rb15b6k3GIPO/mjlZL3o=";
						dontConfigure = true;
						dontFixup = true;
						buildPhase = ''
							export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-fetch
							export SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt
							export GIT_SSL_CAINFO=$SSL_CERT_FILE
							zig build --fetch=all
						'';
						installPhase = ''
							mkdir -p $out
							cp -r "$ZIG_GLOBAL_CACHE_DIR/p" $out/p
						'';
					};
				in pkgs.stdenv.mkDerivation {
					pname = "globlike";
					version = "0.4.0";
					inherit src;
					dontFixup = demo;
					strictDeps = true;
					nativeBuildInputs = [ zig-overlay.packages.${system}."0.16.0" ];
					dontConfigure = true;
					buildPhase = ''
						runHook preBuild
						export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-cache
						mkdir -p "$ZIG_GLOBAL_CACHE_DIR"
						cp -r ${zigDeps}/p "$ZIG_GLOBAL_CACHE_DIR/"
						chmod -R u+w "$ZIG_GLOBAL_CACHE_DIR"
						zig_jobs=()
						if [[ "''${NIX_BUILD_CORES:-}" =~ ^[1-9][0-9]*$ ]]; then zig_jobs=("-j$NIX_BUILD_CORES"); fi
						zig build "''${zig_jobs[@]}" ${if demo then "-Ddemo=true -Dtarget=wasm32-wasi -Doptimize=ReleaseSafe --prefix $out" else if checked then "test -Doptimize=ReleaseSafe --summary all" else "-Doptimize=ReleaseFast --prefix $out"} ${pkgs.lib.optionalString (!demo && pkgs.stdenv.isLinux) "-Dtarget=${pkgs.stdenv.hostPlatform.parsed.cpu.name}-linux-musl"}
						runHook postBuild
					'';
					installPhase = if checked then "mkdir -p $out; touch $out/passed" else "true";
				};
		in {
			packages = forSystems (system: let pkgs = elm-nixpkgs.legacyPackages.${system}; in {
				default = package system false;
				wasm = make system false true;
				guide = import ./web/elm { inherit pkgs; };
				elm-format = pkgs.elmPackages.elm-format;
				pages = import ./web/pages.nix {
					pkgs = nixpkgs.legacyPackages.${system};
					zig = zig-overlay.packages.${system}."0.16.0";
					inherit (self.packages.${system}) wasm guide;
					source = nixpkgs.lib.fileset.toSource { root = ./.; fileset = nixpkgs.lib.fileset.unions [ ./web ./README.md ./LICENSE ./PCRE2-LICENSE.md ./docs/c-api.md ./examples ]; };
				};
			});
			checks = forSystems (system: let
				pkgs = nixpkgs.legacyPackages.${system};
				library = package system false;
				elm = import ./web/elm/checks.nix { pkgs = elm-nixpkgs.legacyPackages.${system}; };
				unit = package system true;
				cApi = pkgs.stdenv.mkDerivation {
					name = "globlike-c-api-check";
					# Consumer sources contain no Zig/core implementation files.
					src = ./tests/c;
					nativeBuildInputs = [ zig-overlay.packages.${system}."0.16.0" pkgs.llvmPackages.llvm ];
					strictDeps = true;
					dontConfigure = true;
					buildPhase = ''
						export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-cache
						unset NIX_CFLAGS_COMPILE NIX_LDFLAGS
						target_flags=(${pkgs.lib.optionalString pkgs.stdenv.isLinux "-target ${pkgs.stdenv.hostPlatform.parsed.cpu.name}-linux-musl"})
						zig cc "''${target_flags[@]}" -std=c11 -Wall -Wextra -Werror -I${library}/include -c consumer.c -o consumer.o
						zig cc "''${target_flags[@]}" consumer.o -L${library}/lib -lgloblike -lpcre2-8 -o consumer
						zig c++ "''${target_flags[@]}" -std=c++11 -Wall -Wextra -Werror -x c++ -I${library}/include -c consumer.c -o cpp-consumer.o
						zig cc "''${target_flags[@]}" cpp-consumer.o -L${library}/lib -lgloblike -lpcre2-8 -o cpp-consumer
						zig cc "''${target_flags[@]}" -std=c11 -Wall -Wextra -Werror -I${library}/include \
							${library}/share/doc/globlike/examples/match.c -L${library}/lib -lgloblike -lpcre2-8 -o example
						# Extract declarations independently of the producer's symbol list.
						sed -nE 's/.* (globlike_[a-z0-9_]+)\(.*/\1/p' ${library}/include/globlike.h | sort -u > declarations
						test -s declarations
						llvm-nm --defined-only ${library}/lib/libgloblike.a | awk '{print $NF}' | sed 's/^_//' | sort -u > exports
						llvm-nm --undefined-only consumer.o | awk '{print $NF}' | sed 's/^_//' | sort -u > calls
						test -z "$(comm -23 declarations exports)"
						test -z "$(comm -23 declarations calls)"
						# Rename the required export in a disposable archive. This must fail to link.
						${pkgs.lib.optionalString pkgs.stdenv.isLinux ''
						llvm-objcopy --redefine-sym globlike_match_v1=globlike_missing_match_v1 ${library}/lib/libgloblike.a missing.a
						if zig cc "''${target_flags[@]}" consumer.o missing.a -L${library}/lib -lpcre2-8 -o missing-consumer >negative.log 2>&1; then
							echo "negative link control unexpectedly succeeded" >&2
							exit 1
						fi
						grep -q 'globlike_match_v1' negative.log
						''}
					'';
					doCheck = true;
					checkPhase = ''
						./consumer
						./cpp-consumer
						test "$(./example)" = match
					'';
					installPhase = "mkdir -p $out; touch $out/passed";
				};
			in {
				inherit elm;
				test = pkgs.runCommand "globlike-tests" {} ''
					test -e ${elm}
					for file in README.html preview.png icon.png; do
						cmp "${self.packages.${system}.pages}/$file" "${./docs}/$file"
					done
					test -f ${unit}/passed
					test -f ${cApi}/passed
					mkdir -p $out
					touch $out/passed
				'';
				c-api = cApi;
				cross = (package system false).overrideAttrs (old: {
					buildPhase = old.buildPhase + ''
						for target in x86_64-linux-musl aarch64-linux-musl x86_64-windows-gnu aarch64-windows-gnu aarch64-macos; do
							zig build "''${zig_jobs[@]}" check -Dtarget=$target -Doptimize=ReleaseSafe
							zig build "''${zig_jobs[@]}" -Dtarget=$target -Doptimize=ReleaseFast --prefix "$TMPDIR/c-api-$target"
							zig cc -target "$target" -std=c11 -Wall -Wextra -Werror \
								-I"$TMPDIR/c-api-$target/include" tests/c/consumer.c \
								-L"$TMPDIR/c-api-$target/lib" -lgloblike -lpcre2-8 -o "$TMPDIR/consumer-$target"
						done
					'';
				});
			});
			devShells = forSystems (system: {
				default = nixpkgs.legacyPackages.${system}.mkShell {
					packages = [ zig-overlay.packages.${system}."0.16.0" ];
				};
			});
		};
}
