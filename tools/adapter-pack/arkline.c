/* arkline.c: the Linux face's end of the line to rfOS (strands/lend.asm)
 *
 *   arkline <script>
 *
 * rfOS gives the face four ports' worth of a line: words in and out at 0x5E0,
 * a frame's head (kind << 16 | bytes) at 0x5E4, "read" at 0x5E8. Frames:
 *   K  a line typed in rfOS        -> the script's input
 *   T  the script's output         -> rfOS's screen
 *   S  "@up" / "@down" from the script -> online or not
 *   H  "@hide" from the script -> the next line typed is a secret (a key):
 *      rfOS shows dots for it, remembers nothing of it, wipes its copy
 *   U  a datagram: from rfOS with the address (4) and port (2) it goes to in
 *      front; to rfOS as it came, only from the address last written to
 * Nothing here knows a key of rfOS's: the datagrams are sealed already.
 */
#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <poll.h>
#include <stdint.h>
#include <string.h>
#include <sys/io.h>
#include <sys/socket.h>
#include <unistd.h>

#define WORD 0x5E0
#define HEAD 0x5E4
#define DONE 0x5E8

static void to_rfos(int kind, const void *p, unsigned n)
{
    const unsigned char *b = p;
    for (unsigned i = 0; i < n; i += 4) {
        uint32_t w = 0;
        memcpy(&w, b + i, n - i < 4 ? n - i : 4);
        outl(w, WORD);
    }
    outl((uint32_t)kind << 16 | n, HEAD);
}

/* a frame from rfOS: its kind, or 0 when none waits */
static int from_rfos(unsigned char *b, unsigned *n)
{
    uint32_t h = inl(HEAD);
    if (!h) return 0;
    *n = h & 0xFFFF;
    for (unsigned i = 0; i < *n; i += 4) {
        uint32_t w = inl(WORD);
        memcpy(b + i, &w, 4);
    }
    outl(0, DONE);
    return h >> 16;
}

/* the script's lines: "@up" and "@down" say where we stand, the rest is text */
static void said(const char *p, unsigned n)
{
    static char line[1024];
    static unsigned k;
    while (n--) {
        char c = *p++;
        line[k++] = c;
        if (c != '\n' && k < sizeof line) continue;
        if (k == 4 && !memcmp(line, "@up", 3)) to_rfos('S', "\1", 1);
        else if (k == 6 && !memcmp(line, "@down", 5)) to_rfos('S', "\0", 1);
        else if (k == 6 && !memcmp(line, "@hide", 5)) to_rfos('H', "", 0);
        else to_rfos('T', line, k);
        k = 0;
    }
}

int main(int argc, char **argv)
{
    int in[2], out[2], s;
    static unsigned char b[4096];
    struct sockaddr_in peer = { .sin_family = AF_INET };
    unsigned n;

    if (argc < 2 || iopl(3) || pipe(in) || pipe(out)) return 1;
    if (inl(HEAD) == 0xFFFFFFFF)         /* not under rfOS (a test): the console */
        return execl("/bin/sh", "sh", argv[1], (char *)0);
    if (!fork()) {
        dup2(in[0], 0); dup2(out[1], 1); dup2(out[1], 2);
        close(in[1]); close(out[0]);
        execl("/bin/sh", "sh", argv[1], (char *)0);
        _exit(1);
    }
    close(in[0]); close(out[1]);
    fcntl(in[1], F_SETFL, O_NONBLOCK);
    s = socket(AF_INET, SOCK_DGRAM, 0);
    /* the fabric's port (strands/wormhole.asm, WF_PORT): everyone on this
       network hears it, and rfOS sorts what came by its first letters */
    int fs = socket(AF_INET, SOCK_DGRAM, 0), one = 1;
    struct sockaddr_in fa = { .sin_family = AF_INET, .sin_port = htons(4790) };
    setsockopt(fs, SOL_SOCKET, SO_BROADCAST, &one, sizeof one);
    setsockopt(fs, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    bind(fs, (struct sockaddr *)&fa, sizeof fa);
    for (;;) {
        struct pollfd f[3] = { { out[0], POLLIN, 0 }, { s, POLLIN, 0 }, { fs, POLLIN, 0 } };
        poll(f, 3, 20);
        if (f[0].revents & POLLIN) {
            ssize_t r = read(out[0], b, 1024);
            if (r > 0) said((char *)b, r);
        }
        for (int i = 0; i < 16; i++) {
            struct sockaddr_in a;
            socklen_t al = sizeof a;
            ssize_t r = recvfrom(s, b, 1500, MSG_DONTWAIT, (struct sockaddr *)&a, &al);
            if (r <= 0) break;
            if (a.sin_addr.s_addr == peer.sin_addr.s_addr && a.sin_port == peer.sin_port)
                to_rfos('U', b, r);
        }
        for (int i = 0; i < 16; i++) {
            ssize_t r = recv(fs, b, 1500, MSG_DONTWAIT);
            if (r <= 0) break;
            if (r > 2 && b[0] == 'F' && b[1] == 'B') to_rfos('U', b, r);
        }
        for (int k; (k = from_rfos(b, &n)); ) {
            if (k == 'K') {
                b[n++] = '\n';
                (void)!write(in[1], b, n);
            } else if (k == 'U' && n > 6 && b[4] == 0x12 && b[5] == 0xB6) {
                struct sockaddr_in to = { .sin_family = AF_INET, .sin_port = htons(4790) };
                memcpy(&to.sin_addr, b, 4);
                sendto(fs, b + 6, n - 6, MSG_DONTWAIT, (struct sockaddr *)&to, sizeof to);
            } else if (k == 'U' && n > 6) {
                memcpy(&peer.sin_addr, b, 4);
                memcpy(&peer.sin_port, b + 4, 2);
                sendto(s, b + 6, n - 6, MSG_DONTWAIT, (struct sockaddr *)&peer, sizeof peer);
            }
        }
    }
}
