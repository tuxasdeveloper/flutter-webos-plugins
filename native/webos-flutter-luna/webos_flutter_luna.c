/* Copyright (c) 2026 Tux Developer
 * SPDX-License-Identifier: Apache-2.0 */
#include "webos_flutter_luna.h"

#include <glib.h>
#include <luna-service2/lunaservice.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define EXPORT __attribute__((visibility("default")))

typedef struct {
    int64_t id;
    char *uri;
    char *payload;
    bool subscribe;
} call_t;

static LSHandle *bus;
static GMainContext *context;
static webos_luna_reply_cb reply_cb;
/* Tokens of the open subscriptions by call id. Only the bus thread uses it. */
static GHashTable *subscriptions;

static void free_call(gpointer data)
{
    call_t *call = data;
    g_free(call->uri);
    g_free(call->payload);
    g_free(call);
}

static bool on_reply(LSHandle *sh, LSMessage *message, void *id)
{
    (void)sh;
    const char *payload = LSMessageGetPayload(message);
    reply_cb((int64_t)(intptr_t)id, strdup(payload ? payload : "{}"));
    return true;
}

static gboolean do_call(gpointer data)
{
    const call_t *call = data;
    void *id = (void *)(intptr_t)call->id;
    LSMessageToken token = LSMESSAGE_TOKEN_INVALID;
    LSError error;
    LSErrorInit(&error);

    bool sent = call->subscribe
        ? LSCall(bus, call->uri, call->payload, on_reply, id, &token, &error)
        : LSCallOneReply(bus, call->uri, call->payload, on_reply, id, &token, &error);
    if (!sent) {
        LSErrorPrint(&error, stderr);
        LSErrorFree(&error);
        reply_cb(call->id, strdup("{\"returnValue\":false,\"errorCode\":-1,"
                                  "\"errorText\":\"The call could not be sent\"}"));
    } else if (call->subscribe) {
        gint64 *key = g_new(gint64, 1);
        LSMessageToken *value = g_new(LSMessageToken, 1);
        *key = call->id;
        *value = token;
        g_hash_table_replace(subscriptions, key, value);
    }
    return G_SOURCE_REMOVE;
}

static gboolean do_cancel(gpointer data)
{
    const LSMessageToken *token = g_hash_table_lookup(subscriptions, data);
    if (token) {
        LSError error;
        LSErrorInit(&error);
        if (!LSCallCancel(bus, *token, &error)) {
            LSErrorPrint(&error, stderr);
            LSErrorFree(&error);
        }
        g_hash_table_remove(subscriptions, data);
    }
    return G_SOURCE_REMOVE;
}

/* Runs f in the bus thread, in the order of the calls. */
static void post(GSourceFunc f, gpointer data, GDestroyNotify destroy)
{
    GSource *source = g_idle_source_new();
    g_source_set_priority(source, G_PRIORITY_DEFAULT);
    g_source_set_callback(source, f, data, destroy);
    g_source_attach(source, context);
    g_source_unref(source);
}

static gpointer run(gpointer loop)
{
    g_main_context_push_thread_default(context);
    g_main_loop_run(loop);
    return NULL;
}

EXPORT int webos_luna_open(const char *name, webos_luna_reply_cb cb)
{
    if (bus)
        return -1;

    LSError error;
    LSErrorInit(&error);
    context = g_main_context_new();
    if (!LSRegister(name, &bus, &error) ||
        !LSGmainContextAttach(bus, context, &error)) {
        LSErrorPrint(&error, stderr);
        LSErrorFree(&error);
        if (bus) {
            LSErrorInit(&error);
            if (!LSUnregister(bus, &error))
                LSErrorFree(&error);
            bus = NULL;
        }
        g_main_context_unref(context);
        context = NULL;
        return -1;
    }

    reply_cb = cb;
    subscriptions = g_hash_table_new_full(g_int64_hash, g_int64_equal, g_free, g_free);
    /* It runs until the process ends. */
    g_thread_unref(g_thread_new("luna", run, g_main_loop_new(context, FALSE)));
    return 0;
}

EXPORT void webos_luna_call(int64_t id, const char *uri, const char *payload, int subscribe)
{
    if (!bus)
        return;
    call_t *call = g_new0(call_t, 1);
    call->id = id;
    call->uri = g_strdup(uri);
    call->payload = g_strdup(payload);
    call->subscribe = subscribe != 0;
    post(do_call, call, free_call);
}

EXPORT void webos_luna_cancel(int64_t id)
{
    if (!bus)
        return;
    gint64 *key = g_new(gint64, 1);
    *key = id;
    post(do_cancel, key, g_free);
}

EXPORT void *webos_luna_alloc(size_t size) { return malloc(size); }
EXPORT void webos_luna_free(void *memory) { free(memory); }
