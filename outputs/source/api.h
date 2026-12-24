#include <stdint.h>
char *ports(void);
void release_ports(char *);
// 0 sent, 1 stale/ambiguous, 2 verification failed, 3 signal failed.
int stop_listener(int32_t pid, uint16_t port, uint64_t start_us,
                  const char *name, const char *host);
uint64_t hunter_start(int32_t pid);
