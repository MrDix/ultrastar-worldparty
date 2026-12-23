/* Presses keys in the game, for tests without a person at the keyboard.
 *
 * The library is loaded into the game with LD_PRELOAD (Linux) or
 * DYLD_INSERT_LIBRARIES (macOS), so no permission to control other programs is
 * needed. AUTOKEYS holds the keys, separated by blanks: "<milliseconds to
 * wait>:<SDL key name>", with "_" for a blank in the name. The key QUIT closes
 * the window.
 *
 * cc -shared -fPIC -o autokeys.so tests/autokeys.c -lpthread -ldl
 */
#define _GNU_SOURCE
#include <ctype.h>
#include <dlfcn.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* the few parts of SDL.h that are needed */
#define SDL_QUIT 0x100
#define SDL_KEYDOWN 0x300
#define SDL_KEYUP 0x301
#define SDL_TEXTINPUT 0x303

typedef union {
  uint32_t type;
  struct {
    uint32_t type, timestamp, window;
    uint8_t state, repeat, padding2, padding3;
    int32_t scancode, sym;
    uint16_t mod;
    uint32_t unused;
  } key;
  struct {
    uint32_t type, timestamp, window;
    char text[32];
  } text;
  uint8_t padding[128];
} Event;

typedef int (*PushEvent)(Event *);
typedef int32_t (*GetKeyFromName)(const char *);
typedef int32_t (*GetScancodeFromKey)(int32_t);
typedef uint32_t (*WasInit)(uint32_t);

static void *run(void *data) {
  PushEvent push = (PushEvent)dlsym(RTLD_DEFAULT, "SDL_PushEvent");
  GetKeyFromName from_name =
      (GetKeyFromName)dlsym(RTLD_DEFAULT, "SDL_GetKeyFromName");
  GetScancodeFromKey scancode =
      (GetScancodeFromKey)dlsym(RTLD_DEFAULT, "SDL_GetScancodeFromKey");
  WasInit was_init = (WasInit)dlsym(RTLD_DEFAULT, "SDL_WasInit");
  char *save = NULL, *item;

  while (!(was_init(0) & 0x20)) /* video */
    usleep(100000);
  for (item = strtok_r(data, " ", &save); item;
       item = strtok_r(NULL, " ", &save)) {
    char *name = strchr(item, ':'), *c;
    Event event;
    if (!name)
      continue;
    *name++ = 0;
    usleep(atoi(item) * 1000);
    fprintf(stderr, "autokeys: %s\n", name);
    memset(&event, 0, sizeof event);
    if (!strcmp(name, "QUIT")) {
      event.type = SDL_QUIT;
      push(&event);
      continue;
    }
    for (c = name; *c; c++)
      if (*c == '_')
        *c = ' ';
    event.key.type = SDL_KEYDOWN;
    event.key.state = 1;
    event.key.sym = from_name(name);
    event.key.scancode = scancode(event.key.sym);
    if (!event.key.sym)
      fprintf(stderr, "autokeys: unknown key\n");
    push(&event);
    if (strlen(name) == 1) {
      Event text;
      memset(&text, 0, sizeof text);
      text.type = SDL_TEXTINPUT;
      text.text.text[0] = tolower((unsigned char)*name);
      push(&text);
    }
    usleep(60000);
    event.key.type = SDL_KEYUP;
    event.key.state = 0;
    push(&event);
  }
  return NULL;
}

__attribute__((constructor)) static void start(void) {
  const char *keys = getenv("AUTOKEYS");
  pthread_t thread;
  /* the library is also loaded into the shell that starts the game */
  if (keys && dlsym(RTLD_DEFAULT, "SDL_PushEvent"))
    pthread_create(&thread, NULL, run, strdup(keys));
}
