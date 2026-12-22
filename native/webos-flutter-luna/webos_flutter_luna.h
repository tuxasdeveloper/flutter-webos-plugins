/* Copyright (c) 2026 Tux Developer
 * SPDX-License-Identifier: Apache-2.0
 *
 * Luna service bus calls for Flutter apps, called from Dart with dart:ffi. The
 * bus runs in a thread of its own, so nothing here blocks the caller. */
#ifndef WEBOS_FLUTTER_LUNA_H
#define WEBOS_FLUTTER_LUNA_H

#include <stddef.h>
#include <stdint.h>

/* Gets each reply, from the bus thread. The receiver frees json with
 * webos_luna_free(). */
typedef void (*webos_luna_reply_cb)(int64_t id, char *json);

/* Registers on the bus as name. Returns 0, or -1 with the reason on stderr. */
int webos_luna_open(const char *name, webos_luna_reply_cb cb);

/* id is the caller's own number for the call, and comes back with the replies.
 * With subscribe, replies keep coming until webos_luna_cancel(). A call that
 * cannot be sent gets a reply with "returnValue":false. */
void webos_luna_call(int64_t id, const char *uri, const char *payload, int subscribe);
void webos_luna_cancel(int64_t id);

void *webos_luna_alloc(size_t size);
void webos_luna_free(void *memory);

#endif
