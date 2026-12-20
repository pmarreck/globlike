#include <globlike.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *source = "**/photo-%r{[0-9]{4}}.jpg";
    const char *path = "album/photo-2026.jpg";
    globlike_pattern *pattern = NULL;
    globlike_diagnostic_v1 diagnostic;
    globlike_status status = globlike_compile_v1((const uint8_t *)source,
        strlen(source), NULL, &pattern, &diagnostic);
    if (status != GLOBLIKE_OK) {
        fprintf(stderr, "compile error %d: %s\n", (int)status, diagnostic.message);
        return 1;
    }
    status = globlike_match_v1(pattern, (const uint8_t *)path, strlen(path), &diagnostic);
    globlike_free_v1(pattern);
    if (status == GLOBLIKE_OK || status == GLOBLIKE_NO_MATCH) {
        puts(status == GLOBLIKE_OK ? "match" : "no match");
        return 0;
    }
    fprintf(stderr, "match error %d: %s\n", (int)status, diagnostic.message);
    return 1;
}
