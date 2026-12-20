#ifndef GLOBLIKE_H
#define GLOBLIKE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ABI v1: layouts, numeric values and suffixed symbols are stable. */
#define GLOBLIKE_ABI_VERSION 1
#define GLOBLIKE_CASE_INSENSITIVE UINT32_C(1)
#define GLOBLIKE_NO_OFFSET SIZE_MAX

typedef struct globlike_pattern globlike_pattern;
typedef int32_t globlike_status;
enum {
    GLOBLIKE_OK = 0,
    GLOBLIKE_NO_MATCH = 1,
    GLOBLIKE_INVALID_ARGUMENT = 2,
    GLOBLIKE_INVALID_PATTERN = 3,
    GLOBLIKE_INVALID_UTF8 = 4,
    GLOBLIKE_UNSUPPORTED = 5,
    GLOBLIKE_OUT_OF_MEMORY = 6,
    GLOBLIKE_RESOURCE_LIMIT = 7,
    GLOBLIKE_ENGINE_ERROR = 8
};

typedef struct {
    uint32_t flags;
    size_t workspace_limit; /* Zero: default; otherwise at least 20 int slots. */
} globlike_options_v1;

enum {
    GLOBLIKE_DIAG_NONE = 0,
    GLOBLIKE_DIAG_UNEXPECTED_CLOSE = 1,
    GLOBLIKE_DIAG_UNCLOSED_EXCERPT = 2,
    GLOBLIKE_DIAG_DANGLING_ESCAPE = 3,
    GLOBLIKE_DIAG_REGEX_SYNTAX = 4,
    GLOBLIKE_DIAG_DFA_UNSUPPORTED = 5,
    GLOBLIKE_DIAG_MATCH_FAILED = 6,
    GLOBLIKE_DIAG_OUT_OF_MEMORY = 7,
    GLOBLIKE_DIAG_WORKSPACE_LIMIT = 8,
    GLOBLIKE_DIAG_INVALID_SUBJECT = 9,
    GLOBLIKE_DIAG_UNCLOSED_REGEX_DELIMITER = 10,
    GLOBLIKE_DIAG_INVALID_REGEX_FLAG = 11,
    GLOBLIKE_DIAG_UNSUPPORTED_GLOB_CLASS = 12,
    GLOBLIKE_DIAG_UNCLOSED_EXTGLOB = 13,
    GLOBLIKE_DIAG_EXTGLOB_NESTING_LIMIT = 14,
    GLOBLIKE_DIAG_INVALID_ARGUMENT = 256,
    GLOBLIKE_DIAG_INVALID_UTF8 = 257
};

typedef struct {
    uint32_t kind;
    int32_t engine_code;
    size_t offset; /* Source byte offset, or GLOBLIKE_NO_OFFSET. */
    char message[256]; /* Always NUL terminated; may be truncated. */
} globlike_diagnostic_v1;

/* UTF-8 bytes; embedded NULs are data, not terminators. NULL is valid only
 * with length zero. Non-NULL pointers must cover the supplied byte length.
 * Options and diagnostic may be NULL. Unknown option flags are rejected.
 * out_pattern must be writable; it is set to NULL on failure. Success owns
 * a copy of the pattern, so the input buffer may then be changed or freed.
 * Diagnostics are cleared on entry, including success and ordinary misses.
 * Struct pointers must be aligned, writable where applicable, and must not
 * overlap inputs, each other, or the handle's storage. */
globlike_status globlike_compile_v1(const uint8_t *source, size_t length,
    const globlike_options_v1 *options, globlike_pattern **out_pattern,
    globlike_diagnostic_v1 *diagnostic);

/* Returns OK for a match, NO_MATCH for a miss, or a distinct error status.
 * The subject is borrowed for this call only. A handle owns mutable scratch:
 * serialize operations on it; independent handles may be used concurrently. */
globlike_status globlike_match_v1(globlike_pattern *pattern,
    const uint8_t *subject, size_t length, globlike_diagnostic_v1 *diagnostic);

/* NULL is a no-op. Otherwise free a live handle exactly once through this
 * function, never through free(). The pointer is invalid after this call. */
void globlike_free_v1(globlike_pattern *pattern);

#ifdef __cplusplus
}
#endif
#endif
