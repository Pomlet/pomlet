#pragma once

#include <webkit/webkit.h>

typedef struct OrielPasskeyPortal OrielPasskeyPortal;

/* parent_window identifies the view's window to the portal ("x11:XID", "wayland:HANDLE" or ""). */
OrielPasskeyPortal *oriel_passkey_portal_new(WebKitWebView *view, const char *parent_window);
void oriel_passkey_portal_set_parent(OrielPasskeyPortal *portal, const char *parent_window);
gboolean oriel_passkey_portal_message(OrielPasskeyPortal *portal, WebKitUserMessage *message);
void oriel_passkey_portal_cancel(OrielPasskeyPortal *portal);
void oriel_passkey_portal_free(OrielPasskeyPortal *portal);
