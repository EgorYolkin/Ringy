#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
  void (*reset)(void);
  void (*add)(const uint16_t *path);
  int (*prepare)(void);
  int (*sector)(int x, int y);
  float (*angle)(int index);
  uint16_t (*glyph)(int index);
  void (*hub)(uint16_t *title, uint16_t *detail);
  void (*label)(int index, uint16_t *buffer);
  void (*execute)(int index);
} RingCallbacks;

int runRing(RingCallbacks callbacks);
int exportFile(const uint16_t *source, const uint16_t *target, const uint16_t *action);
void ringMessage(const uint16_t *text);
void copyText(const uint16_t *text);
void showClipboard(void);
void toggleAwake(void);
void showFolder(const uint16_t *path);
#ifdef __cplusplus
}
#endif
