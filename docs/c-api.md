# C API v1

Compile a pattern once, reuse it for paths, and free it with
`globlike_free_v1`. The public [header](../include/globlike.h) defines the
complete ABI; [match.c](../examples/match.c) is a standalone example.
The existing Zig API and pattern grammar are unchanged.

## Build and run the example

On Linux x86_64, from this checkout:

```sh
./build
nix develop -c zig cc -target x86_64-linux-musl -std=c11 \
  -Iresult/include result/share/doc/globlike/examples/match.c \
  -Lresult/lib -lgloblike -lpcre2-8 -o /tmp/globlike-example
/tmp/globlike-example
# match
```

The installation supplies `include/globlike.h`, `lib/libgloblike.a`,
`lib/libpcre2-8.a`, and the example. Link both archives in that order, followed
by the target C runtime (a C compiler driver supplies it). The public header
does not require PCRE2 headers. C++ consumers can include it directly.

The default Linux artifacts target static musl. Match your consumer's target
and libc to the archives; do not link these archives into a glibc application.
The build matrix also compiles and links consumers for Linux ARM64/musl,
Windows x86_64/ARM64 with MinGW, and macOS ARM64. The C API currently ships
as a static archive, not a shared library. Foreign-target checks establish
compilation and linkage, not native execution. Runtime acceptance runs on
the host selected by `./test`.

## Contract

- The `_v1` symbols and struct layouts are the versioned ABI. An incompatible
  future ABI must use new names while retaining v1. Do not serialize opaque
  handles or diagnostic struct bytes.
- Inputs are UTF-8 byte spans. Embedded zero bytes are ordinary data. A null
  data pointer is valid only with length zero; non-null pointers must cover
  the supplied length. Invalid UTF-8 is an error, even when an earlier part
  of the subject would not match. Lengths exceeding `PTRDIFF_MAX` are rejected.
- `globlike_compile_v1` requires a writable output-handle pointer. It sets
  that output to null on failure and returns a live owned handle on success.
  The input pattern is copied. Subjects are borrowed only for the match call.
  Free any prior handle before reusing its output slot.
- Free each successful handle once with `globlike_free_v1`; freeing null is
  harmless. Never use C `free()` on a handle. Null match handles are rejected;
  forged, freed or concurrently freed pointers are outside the contract.
- Null options select the defaults. Otherwise initialize every field of
  `globlike_options_v1`: `flags = 0` and `workspace_limit = 0` select defaults.
  The only flag is `GLOBLIKE_CASE_INSENSITIVE`, which affects glob text;
  regex excerpts retain their own case scope. Unknown flags are rejected.
  The workspace limit counts `int` slots, defaults to 262144, and nonzero
  values below 20 are raised to 20. It is not a total memory or CPU limit.
- Diagnostics are optional caller-owned structs. Each call clears them,
  including ordinary misses. Errors provide a kind, engine code when
  applicable, source byte offset or `GLOBLIKE_NO_OFFSET`, and a terminated
  message of at most 255 bytes. Messages are descriptive, not a stable format
  to parse. Diagnostics remain valid after freeing the handle.
- Struct pointers must be properly aligned and valid for their declared
  access. Outputs must not overlap inputs, each other, or handle storage.
  The API does not validate arbitrary address accessibility.
- Serialize operations on a single handle because matching uses mutable
  scratch storage. Separate handles can be used concurrently. No global
  last-error state or caller allocator is used. Ordinary input and resource
  failures return status codes; no language exception crosses the C ABI.

## Results

`GLOBLIKE_OK` means successful compilation or a match. `GLOBLIKE_NO_MATCH`
means an ordinary miss and is returned only by matching. Never treat all
nonzero results as misses.

| Status | Meaning |
| --- | --- |
| `GLOBLIKE_INVALID_ARGUMENT` | Invalid null/length combination, missing output/handle, or unknown flags |
| `GLOBLIKE_INVALID_PATTERN` | Malformed pattern syntax |
| `GLOBLIKE_INVALID_UTF8` | Invalid input encoding |
| `GLOBLIKE_UNSUPPORTED` | Regex outside the DFA subset or unsupported locale class |
| `GLOBLIKE_OUT_OF_MEMORY` | Allocation failure |
| `GLOBLIKE_RESOURCE_LIMIT` | Workspace, nesting, or engine resource limit |
| `GLOBLIKE_ENGINE_ERROR` | Other matching failure |

`./test` includes a separately built C consumer whose source tree contains
no Zig implementation files. It checks real installed symbols, byte-span
and ownership behavior, errors, and the example. A negative link control
must fail on Linux when the required matcher export is removed from a disposable
copy of the archive. Internal tests sweep Zig allocation failures; they
do not simulate every possible libc/PCRE2 allocation failure.
