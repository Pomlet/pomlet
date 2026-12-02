#pragma once

#include <webkit/webkit.h>

typedef struct PomletPasskeyPortal PomletPasskeyPortal;

/* parent_window identifies the view's window to the portal ("x11:XID", "wayland:HANDLE" or ""). */
PomletPasskeyPortal *pomlet_passkey_portal_new(WebKitWebView *view, const char *parent_window);
void pomlet_passkey_portal_set_parent(PomletPasskeyPortal *portal, const char *parent_window);
gboolean pomlet_passkey_portal_message(PomletPasskeyPortal *portal, WebKitUserMessage *message);
void pomlet_passkey_portal_cancel(PomletPasskeyPortal *portal);
void pomlet_passkey_portal_free(PomletPasskeyPortal *portal);
