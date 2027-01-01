#pragma once
#include <stdint.h>
#include <TargetConditionals.h>

/// Called from any thread; `json` is valid only during the call.
typedef void (*tsugi_callback)(void *context, const char *json);

int32_t tsugi_start(const char *options, tsugi_callback callback, void *context);
void tsugi_call(uint64_t call, const char *request);
void tsugi_answer(uint64_t prompt, const char *answer);
void tsugi_cancel(uint64_t call);

/// The browser's filter engine. Every text returned is freed with `tsugi_shield_free`.
typedef struct tsugi_shield tsugi_shield;
char *tsugi_shield_build(const char *folder);
tsugi_shield *tsugi_shield_open(const char *folder);
void tsugi_shield_close(tsugi_shield *shield);
char *tsugi_shield_page(const tsugi_shield *shield, const char *url);
char *tsugi_shield_doubles(const tsugi_shield *shield);
char *tsugi_shield_more(const tsugi_shield *shield, const char *names);
char *tsugi_shield_check(const tsugi_shield *shield, const char *url, const char *page, const char *kind);
char *tsugi_shield_move(const tsugi_shield *shield, const char *request);
char *tsugi_shield_site(const char *url);
void tsugi_shield_free(char *text);

/// The browser's own VPN. `conf` holds a secret key: it is never kept or written on that side.
int32_t tsugi_veil_check(const char *conf);
int32_t tsugi_veil_start(const char *conf, const char *user, const char *pass, uint16_t port);
int32_t tsugi_veil_state(void);
_Bool tsugi_veil_open(void);
void tsugi_veil_stop(void);
#if TARGET_OS_SIMULATOR
_Bool tsugi_veil_peer(uint16_t target, char *out, uintptr_t size);
#endif

/// Finds a face and where its eyes are. `out` has room for eleven numbers.
typedef struct tsugi_faces tsugi_faces;
tsugi_faces *tsugi_faces_open(const char *folder);
void tsugi_faces_close(tsugi_faces *faces);
_Bool tsugi_faces_look(tsugi_faces *faces, const uint8_t *bgra, uintptr_t width, uintptr_t height, uintptr_t stride, float fov, float *out);
