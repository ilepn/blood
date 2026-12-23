#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* Uses the heap, formatted output and string functions of the C runtime. */
int probe_length(int n) {
    char *text = malloc(64);
    if (!text) return -1;
    snprintf(text, 64, "value=%d", n);
    int length = (int)strlen(text);
    free(text);
    return length;
}
