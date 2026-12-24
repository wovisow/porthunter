#include <unistd.h>
#include <libproc.h>
#include <stdint.h>

// Zero means the kernel could not supply a usable process identity.
uint64_t hunter_start(int32_t pid) {
    struct proc_bsdinfo info = {0};
    if (pid <= 1 || proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, sizeof info) != sizeof info ||
        info.pbi_uid != getuid() || info.pbi_pid != (uint32_t)pid || !info.pbi_start_tvsec || info.pbi_start_tvusec >= 1000000)
        return 0;
    return info.pbi_start_tvsec * 1000000ULL + info.pbi_start_tvusec;
}

int hunter_path(int pid, char *buffer, uint32_t size) {
    return proc_pidpath(pid, buffer, size);
}
