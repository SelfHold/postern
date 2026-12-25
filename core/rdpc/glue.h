// The C side of an RDP session (glue_freerdp.c): a thin layer over
// libfreerdp 3. Every call on one context runs on the session's own OS
// thread, except pst_abort and the wake event, which are thread-safe.
#ifndef POSTERN_RDP_GLUE_H
#define POSTERN_RDP_GLUE_H

#include <stddef.h>
#include <stdint.h>

typedef struct pst_session pst_session;

pst_session* pst_new(uintptr_t handle);
// pst_set_* copy the strings. NULL or "" leaves a setting as it is.
int pst_configure(pst_session* s, const char* host, uint32_t port, const char* user, const char* domain,
                  const char* password, uint32_t width, uint32_t height);
int pst_set_gateway(pst_session* s, const char* host, uint32_t port, int bypass_local, int same_credentials,
                    const char* user, const char* domain, const char* password);
// pst_add_drive shares a folder of this device as a drive of the session.
int pst_add_drive(pst_session* s, const char* name, const char* path);
// pst_set_audio plays the session's sound here and records this device's
// microphone into it (PulseAudio, else ALSA).
int pst_set_audio(pst_session* s, int playback, int capture);
int pst_connect(pst_session* s);
// pst_wait waits for network data, the wake event or the timeout (ms).
int pst_wait(pst_session* s, uint32_t timeout_ms);
// pst_check handles what arrived; 0 = the session is over.
int pst_check(pst_session* s);
uint32_t pst_last_error(pst_session* s);
const char* pst_error_string(uint32_t code);
void pst_wake(pst_session* s);
void pst_abort(pst_session* s);
void pst_free(pst_session* s);

int pst_mouse(pst_session* s, uint16_t flags, uint16_t x, uint16_t y);
int pst_xmouse(pst_session* s, uint16_t flags, uint16_t x, uint16_t y);
int pst_key(pst_session* s, int down, uint32_t scancode);
int pst_pause(pst_session* s);
// pst_clip_set takes this device's clipboard in a format (13: UTF-16LE
// text with a terminating 0; 8: a DIB; len 0 = empty) and offers it to the
// server.
int pst_clip_set(pst_session* s, uint32_t format, const char* data, size_t len);

#endif
