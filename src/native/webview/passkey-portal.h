#pragma once

#include <webkit/webkit.h>

typedef struct OrielPasskeyPortal OrielPasskeyPortal;

OrielPasskeyPortal *oriel_passkey_portal_new(WebKitWebView *view, guint32 parent_xid);
gboolean oriel_passkey_portal_message(OrielPasskeyPortal *portal, WebKitUserMessage *message);
void oriel_passkey_portal_cancel(OrielPasskeyPortal *portal);
void oriel_passkey_portal_free(OrielPasskeyPortal *portal);
