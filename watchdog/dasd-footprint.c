#include <errno.h>
#include <libproc.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>

static int parse_pid(const char *text, int *pid) {
  char *end = NULL;
  long value = strtol(text, &end, 10);
  if (text[0] == '\0' || end == NULL || *end != '\0' || value <= 0 || value > 9999999) {
    return -1;
  }
  *pid = (int)value;
  return 0;
}

int main(int argc, char **argv) {
  if (argc < 2) {
    fprintf(stderr, "usage: %s pid [pid ...]\n", argv[0]);
    return 2;
  }

  int exit_code = 0;

  for (int i = 1; i < argc; i++) {
    int pid = 0;
    if (parse_pid(argv[i], &pid) != 0) {
      fprintf(stderr, "%s: invalid pid: %s\n", argv[0], argv[i]);
      exit_code = 2;
      continue;
    }

    struct rusage_info_v6 info;
    memset(&info, 0, sizeof(info));

    if (proc_pid_rusage(pid, RUSAGE_INFO_V6, (rusage_info_t *)&info) != 0) {
      fprintf(stderr, "%s: proc_pid_rusage(%d): %s\n", argv[0], pid, strerror(errno));
      exit_code = 1;
      continue;
    }

    printf("%d %llu %llu\n",
           pid,
           (unsigned long long)info.ri_phys_footprint,
           (unsigned long long)info.ri_resident_size);
  }

  return exit_code;
}
