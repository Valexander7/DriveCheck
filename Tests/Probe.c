#include "../Sources/Guard.h"
#include <stdio.h>
// Only invoked on a fixture produced in a fresh temporary directory. No reads,
// writes, deletions or file creation even if the sandbox policy is broken.
int main(int argc, char **argv) {
    if (argc != 3 || strncmp(argv[1], "/private/tmp/DriveCheckTests.", 29) != 0) return 2;
    if (!dc_guard()) return 3;
    struct stat info;
    if (lstat(argv[1], &info) || !S_ISREG(info.st_mode)) return 4;
    int denied[] = { O_RDONLY, O_WRONLY, O_RDWR };
    for (int i=0; i<3; ++i) {
        int fd = open(argv[1],denied[i] | O_NOFOLLOW_ANY);
        if (fd >= 0 || (errno != EPERM && errno != EACCES)) return 5+i;
    }
    int dir=open(argv[2],O_DIRECTORY|O_NOFOLLOW_ANY|O_RDONLY);
    if (dir<0) return 8;
    // Even if a path replaces a believed directory between stat and open,
    // dc_child must reject the link, file and parent traversal.
    if (fstat(dir,&info) || dc_child(dir,"link",&info) != -1 ||
        dc_child(dir,"sample.txt",&info) != -1 || dc_child(dir,"..",&info) != -1) return 9;
    close(dir);
    puts("Directory access allowed. Regular file reads and writes refused.");
}
