#include <globlike.h>
#include <stdio.h>
#include <string.h>

#define CHECK(expr) do { if (!(expr)) { fprintf(stderr, "line %d: %s\n", __LINE__, #expr); return 1; } } while (0)
#define BYTES(s) (const uint8_t *)(s), sizeof(s) - 1

int main(void) {
    globlike_pattern *pattern = NULL;
    globlike_diagnostic_v1 diagnostic;
    memset(&diagnostic, 0xa5, sizeof diagnostic);
    CHECK(globlike_compile_v1(BYTES("**/@(*.jpg|*.png)"), NULL, &pattern, &diagnostic) == GLOBLIKE_OK);
    CHECK(pattern != NULL);
    CHECK(diagnostic.kind == GLOBLIKE_DIAG_NONE && diagnostic.engine_code == 0);
    CHECK(diagnostic.offset == GLOBLIKE_NO_OFFSET && diagnostic.message[0] == '\0');
    CHECK(globlike_match_v1(pattern, BYTES("photos/a.jpg"), &diagnostic) == GLOBLIKE_OK);
    CHECK(globlike_match_v1(pattern, BYTES("a.png"), NULL) == GLOBLIKE_OK);
    CHECK(globlike_match_v1(pattern, BYTES("a.txt"), &diagnostic) == GLOBLIKE_NO_MATCH);
    CHECK(diagnostic.kind == GLOBLIKE_DIAG_NONE);
    CHECK(globlike_match_v1(pattern, NULL, 1, &diagnostic) == GLOBLIKE_INVALID_ARGUMENT);
    CHECK(diagnostic.kind == GLOBLIKE_DIAG_INVALID_ARGUMENT);
    CHECK(globlike_match_v1(pattern, BYTES("\xff"), &diagnostic) == GLOBLIKE_INVALID_UTF8);
    CHECK(globlike_match_v1(pattern, BYTES("a.png"), &diagnostic) == GLOBLIKE_OK);
    CHECK(diagnostic.message[0] == '\0');
    globlike_free_v1(pattern);
    globlike_free_v1(NULL);

    CHECK(globlike_compile_v1(BYTES("glob:%r["), NULL, &pattern, &diagnostic) == GLOBLIKE_INVALID_PATTERN);
    CHECK(pattern == NULL && diagnostic.kind == GLOBLIKE_DIAG_UNCLOSED_EXCERPT);
    CHECK(diagnostic.offset == 5 && diagnostic.message[0] != '\0');
    CHECK(globlike_compile_v1(BYTES("regex:("), NULL, &pattern, &diagnostic) == GLOBLIKE_INVALID_PATTERN);
    CHECK(diagnostic.engine_code > 0 && diagnostic.message[255] == '\0');
    CHECK(globlike_compile_v1(BYTES("regex:(a)\\1"), NULL, &pattern, &diagnostic) == GLOBLIKE_UNSUPPORTED);
    CHECK(globlike_compile_v1(BYTES("\xff"), NULL, &pattern, &diagnostic) == GLOBLIKE_INVALID_UTF8);
    CHECK(pattern == NULL);
    CHECK(globlike_compile_v1(NULL, 1, NULL, &pattern, &diagnostic) == GLOBLIKE_INVALID_ARGUMENT);
    CHECK(globlike_compile_v1(NULL, 0, NULL, NULL, NULL) == GLOBLIKE_INVALID_ARGUMENT);
    CHECK(globlike_match_v1(NULL, NULL, 0, NULL) == GLOBLIKE_INVALID_ARGUMENT);
    globlike_options_v1 options = { UINT32_C(2), 0 };
    CHECK(globlike_compile_v1(BYTES("*"), &options, &pattern, NULL) == GLOBLIKE_INVALID_ARGUMENT);

    CHECK(globlike_compile_v1(NULL, 0, NULL, &pattern, NULL) == GLOBLIKE_OK);
    CHECK(globlike_match_v1(pattern, NULL, 0, NULL) == GLOBLIKE_OK);
    CHECK(globlike_match_v1(pattern, BYTES("x"), NULL) == GLOBLIKE_NO_MATCH);
    globlike_free_v1(pattern);
    /* Explicit byte counts must survive embedded zeros at every position. */
    const uint8_t binary[][3] = { {0, 'b', 'c'}, {'a', 0, 'c'}, {'a', 'b', 0} };
    for (size_t i = 0; i < 3; ++i) {
        uint8_t source[3];
        memcpy(source, binary[i], 3);
        CHECK(globlike_compile_v1(source, 3, NULL, &pattern, NULL) == GLOBLIKE_OK);
        memset(source, 'x', 3); /* The compiled handle owns its input. */
        CHECK(globlike_match_v1(pattern, binary[i], 3, NULL) == GLOBLIKE_OK);
        CHECK(globlike_match_v1(pattern, binary[i], i, NULL) == GLOBLIKE_NO_MATCH);
        globlike_free_v1(pattern);
    }
    options.flags = GLOBLIKE_CASE_INSENSITIVE;
    CHECK(globlike_compile_v1(BYTES("A%r{bc}"), &options, &pattern, NULL) == GLOBLIKE_OK);
    CHECK(globlike_match_v1(pattern, BYTES("abc"), NULL) == GLOBLIKE_OK);
    CHECK(globlike_match_v1(pattern, BYTES("ABC"), NULL) == GLOBLIKE_NO_MATCH);
    globlike_free_v1(pattern);
    options.flags = 0;
    options.workspace_limit = 20;
    CHECK(globlike_compile_v1(BYTES("regex:(?:a|aa|aaa|aaaa|aaaaa)*z"), &options, &pattern, NULL) == GLOBLIKE_OK);
    CHECK(globlike_match_v1(pattern, BYTES("aaaaaaaaaaaaaaaaaaaaz"), &diagnostic) == GLOBLIKE_RESOURCE_LIMIT);
    CHECK(diagnostic.kind == GLOBLIKE_DIAG_WORKSPACE_LIMIT && diagnostic.engine_code < 0);
    globlike_free_v1(pattern);
    puts("C ABI: compile, match, miss, diagnostics, ownership, and binary inputs passed");
    return 0;
}
