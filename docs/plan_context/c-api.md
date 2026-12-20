# C ABI delivery

The December 20 consumer request requires a C-callable version of the existing
in-memory matcher, with installed headers and actual exports. Version 0.4.0
adds a static C ABI v1 alongside the existing Zig module. It does not change
pattern syntax or add filesystem traversal, brace expansion, or execution.

The contract lives in `include/globlike.h`, usage in `docs/c-api.md`, and the
copyable example in `examples/match.c`. The C acceptance derivation receives
only C test sources and the installed library, never core implementation
sources. It checks the header's function inventory against both defined
archive symbols and external consumer references. On Linux a disposable
archive with its matcher export renamed must fail to link. The behavioral
consumer was observed failing against stub exports before implementation.

Native verification on December 20 passed 41 Zig tests (39 existing matcher
tests and two C-wrapper allocation/error tests), the standalone C and C++
consumers, the installed example, export inventory, and negative link control.
The Zig tests executed in 66 ms; their Nix build phase took 1 minute 47 seconds.
The ReleaseFast library and consumer build phases took 57 and 36 seconds.
These are Linux x86_64 execution results, not foreign-target execution claims.

The October 28 consolidation request was already satisfied by `8fb0bca` and
recorded in `5976ebd`: the separate glob CLI pins globlike and uses its nested
extended-glob grammar. No second grammar implementation is needed here.

The December documentation/data-format review found no library-owned settings,
preferences, logs, or persistent application state to migrate. GitHub reported
zero stars on December 20. The new interface is additive regardless of that
count. Existing pattern syntax, Zig API, Nix lockfile and upstream dependency
formats are preserved. The README now describes both entry points and shows a
concrete pattern; the short C API reference remains Markdown. No publishing
or hosting change is needed.
