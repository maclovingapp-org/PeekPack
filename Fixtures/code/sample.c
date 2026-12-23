#include <stdio.h>
#include <string.h>

#define MAX_LINE 256

/* Prints each line of a file with its number. */
int main(int argc, char *argv[]) {
    if (argc < 2) {
        fprintf(stderr, "usage: %s file\n", argv[0]);
        return 1;
    }
    FILE *file = fopen(argv[1], "r");
    if (file == NULL) return 2;
    char line[MAX_LINE];
    unsigned int number = 0;
    while (fgets(line, sizeof line, file) != NULL) {
        printf("%4u  %s", ++number, line);
    }
    fclose(file);
    return 0;
}
