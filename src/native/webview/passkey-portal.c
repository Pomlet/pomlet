/* The GTK process mediates passkeys; the sandboxed web process supplies an
 * engine-derived main-frame origin. Authentication payloads are never logged. */
#include "passkey-portal.h"
#include <json-glib/json-glib.h>
#include <libsoup/soup.h>
#include <math.h>
#include <string.h>

#define PORTAL_NAME "org.freedesktop.portal.Desktop"
#define PORTAL_PATH "/org/freedesktop/portal/desktop"
#define CREDENTIAL_IFACE "org.freedesktop.portal.experimental.Credential"
#define REQUEST_IFACE "org.freedesktop.portal.Request"
#define MAX_JSON (128 * 1024)

typedef struct Pending Pending;

struct OrielPasskeyPortal {
    guint references;
    gboolean closed;
    WebKitWebView *view;
    char *parent;
    Pending *pending;
    Pending *capabilities;
};

struct Pending {
    guint references;
    OrielPasskeyPortal *portal;
    WebKitUserMessage *message;
    GCancellable *cancellable;
    GDBusConnection *connection;
    guint subscription, timeout;
    guint64 identifier;
    char *origin, *operation, *json, *path, *token;
    gboolean done, submitted;
};

static OrielPasskeyPortal *portal_ref(OrielPasskeyPortal *portal)
{
    ++portal->references;
    return portal;
}

static void portal_unref(OrielPasskeyPortal *portal)
{
    if (!--portal->references) {
        g_object_unref(portal->view);
        g_free(portal->parent);
        g_free(portal);
    }
}

static Pending *pending_ref(Pending *pending)
{
    ++pending->references;
    return pending;
}

static void pending_unref(gpointer data)
{
    Pending *pending = data;
    if (--pending->references)
        return;

    g_clear_object(&pending->message);
    g_clear_object(&pending->cancellable);
    g_clear_object(&pending->connection);
    g_free(pending->origin);
    g_free(pending->operation);
    g_free(pending->json);
    g_free(pending->path);
    g_free(pending->token);
    portal_unref(pending->portal);
    g_free(pending);
}

static void reply(WebKitUserMessage *message, gboolean success, const char *error, const char *json)
{
    WebKitUserMessage *response = webkit_user_message_new("oriel.webauthn.reply",
        g_variant_new("(bss)", success, error ? error : "", json ? json : "{}"));
    g_object_ref_sink(response);
    webkit_user_message_send_reply(message, response);
    g_object_unref(response);
}

static void finish(Pending *pending, gboolean success, const char *error, const char *json,
                   gboolean close_request)
{
    if (pending->done)
        return;

    pending_ref(pending);
    pending->done = TRUE;
    if (close_request && pending->submitted && pending->connection && pending->path)
        g_dbus_connection_call(pending->connection, PORTAL_NAME, pending->path,
            REQUEST_IFACE, "Close", NULL, NULL, G_DBUS_CALL_FLAGS_NO_AUTO_START,
            3000, NULL, NULL, NULL);
    g_cancellable_cancel(pending->cancellable);
    if (pending->subscription) {
        g_dbus_connection_signal_unsubscribe(pending->connection, pending->subscription);
        pending->subscription = 0;
    }
    if (pending->timeout) {
        g_source_remove(pending->timeout);
        pending->timeout = 0;
    }
    reply(pending->message, success, error, json);
    if (pending->portal->pending == pending) {
        pending->portal->pending = NULL;
        pending_unref(pending);
    } else if (pending->portal->capabilities == pending) {
        pending->portal->capabilities = NULL;
        pending_unref(pending);
    }
    pending_unref(pending);
}

static gboolean expired(gpointer data)
{
    Pending *pending = data;
    pending->timeout = 0;
    finish(pending, FALSE, "NotAllowedError", NULL, TRUE);
    return G_SOURCE_REMOVE;
}

/* Reject IP literals, opaque origins and credentials in URLs. Only the
 * current HTTPS main document may initiate a ceremony. */
static char *origin_for_uri(const char *text, gboolean origin_only)
{
    if (!text || strlen(text) > 8192)
        return NULL;
    GUri *uri = g_uri_parse(text, G_URI_FLAGS_NONE, NULL);
    if (!uri)
        return NULL;

    const char *host = g_uri_get_host(uri);
    const char *path = g_uri_get_path(uri);
    gboolean valid = !g_strcmp0(g_uri_get_scheme(uri), "https") && host &&
        !g_uri_get_userinfo(uri) && !g_hostname_is_ip_address(host) && strchr(host, '.') &&
        (!origin_only || ((!path || !*path || !strcmp(path, "/")) &&
                         !g_uri_get_query(uri) && !g_uri_get_fragment(uri)));
    char *ascii = valid ? g_hostname_to_ascii(host) : NULL;
    char *lower = ascii ? g_ascii_strdown(ascii, -1) : NULL;
    char *origin = lower ? g_uri_join(G_URI_FLAGS_NONE, "https", NULL, lower,
        g_uri_get_port(uri) == 443 ? -1 : g_uri_get_port(uri), "", NULL, NULL) : NULL;
    g_free(ascii);
    g_free(lower);
    g_uri_unref(uri);
    return origin;
}

static const char *json_string(JsonObject *object, const char *name)
{
    JsonNode *node = json_object_get_member(object, name);
    return node && JSON_NODE_HOLDS_VALUE(node) && json_node_get_value_type(node) == G_TYPE_STRING
        ? json_node_get_string(node) : NULL;
}

static gboolean base64url(const char *text)
{
    if (!text || !*text)
        return FALSE;
    for (const char *p = text; *p; ++p)
        if (!g_ascii_isalnum(*p) && *p != '-' && *p != '_')
            return FALSE;
    return TRUE;
}

static char *prepare_options(const char *json, const char *origin, gboolean create,
                             guint *timeout, const char **error)
{
    *error = "TypeError";
    if (strlen(json) > MAX_JSON)
        return NULL;
    JsonParser *parser = json_parser_new();
    char *result = NULL;
    if (!json_parser_load_from_data(parser, json, -1, NULL))
        goto out;
    JsonNode *root = json_parser_get_root(parser);
    if (!JSON_NODE_HOLDS_OBJECT(root))
        goto out;

    JsonObject *options = json_node_get_object(root);
    if (!base64url(json_string(options, "challenge")))
        goto out;
    GUri *uri = g_uri_parse(origin, G_URI_FLAGS_NONE, NULL);
    if (!uri)
        goto out;
    const char *host = g_uri_get_host(uri);
    JsonObject *rp = options;
    if (create) {
        JsonNode *node = json_object_get_member(options, "rp");
        if (!node || !JSON_NODE_HOLDS_OBJECT(node)) {
            g_uri_unref(uri);
            goto out;
        }
        rp = json_node_get_object(node);
    }
    const char *key = create ? "id" : "rpId";
    const char *rp_id = json_string(rp, key);
    if (json_object_has_member(rp, key) && !rp_id) {
        g_uri_unref(uri);
        goto out;
    }
    if (!rp_id)
        rp_id = host;
    char *ascii = g_hostname_to_ascii(rp_id);
    char *domain = ascii ? g_ascii_strdown(ascii, -1) : NULL;
    g_free(ascii);
    gsize host_length = strlen(host), domain_length = domain ? strlen(domain) : 0;
    gboolean exact = domain && !strcmp(host, domain);
    gboolean suffix = domain_length && host_length > domain_length &&
        host[host_length - domain_length - 1] == '.' &&
        !strcmp(host + host_length - domain_length, domain);
    gboolean valid = domain && strchr(domain, '.') && !g_hostname_is_ip_address(domain) &&
        domain[0] != '.' && domain[domain_length - 1] != '.' &&
        (exact || (suffix && !soup_tld_domain_is_public_suffix(domain)));
    if (!valid) {
        *error = "SecurityError";
        g_free(domain);
        g_uri_unref(uri);
        goto out;
    }
    json_object_set_string_member(rp, key, domain);
    g_free(domain);
    g_uri_unref(uri);

    JsonNode *duration = json_object_get_member(options, "timeout");
    if (duration && JSON_NODE_HOLDS_VALUE(duration)) {
        GType type = json_node_get_value_type(duration);
        if (type == G_TYPE_INT64 || type == G_TYPE_DOUBLE) {
            double value = json_node_get_double(duration);
            if (isfinite(value) && value > 0)
                *timeout = (guint)CLAMP(value, 1, 120000);
        }
    }
    JsonGenerator *generator = json_generator_new();
    json_generator_set_root(generator, root);
    result = json_generator_to_data(generator, NULL);
    g_object_unref(generator);
out:
    g_object_unref(parser);
    return result;
}

static gboolean valid_response(const char *json, gboolean create)
{
    if (!json || strlen(json) > MAX_JSON)
        return FALSE;
    JsonParser *parser = json_parser_new();
    gboolean valid = json_parser_load_from_data(parser, json, -1, NULL);
    JsonNode *root = valid ? json_parser_get_root(parser) : NULL;
    valid = root && JSON_NODE_HOLDS_OBJECT(root);
    if (valid) {
        JsonObject *credential = json_node_get_object(root);
        JsonNode *response_node = json_object_get_member(credential, "response");
        valid = !g_strcmp0(json_string(credential, "type"), "public-key") &&
            base64url(json_string(credential, "id")) && base64url(json_string(credential, "rawId")) &&
            response_node && JSON_NODE_HOLDS_OBJECT(response_node);
        if (valid) {
            JsonObject *response = json_node_get_object(response_node);
            valid = base64url(json_string(response, "clientDataJSON")) && (create
                ? base64url(json_string(response, "attestationObject"))
                : base64url(json_string(response, "authenticatorData")) &&
                  base64url(json_string(response, "signature")));
        }
    }
    g_object_unref(parser);
    return valid;
}

static void response_received(GDBusConnection *connection, const char *sender, const char *path,
                              const char *interface, const char *signal, GVariant *parameters,
                              gpointer data)
{
    Pending *pending = pending_ref(data);
    if (!pending->done) {
        if (!g_variant_is_of_type(parameters, G_VARIANT_TYPE("(ua{sv})"))) {
            finish(pending, FALSE, "UnknownError", NULL, TRUE);
        } else {
            guint32 code;
            GVariant *results;
            g_variant_get(parameters, "(u@a{sv})", &code, &results);
            const char *type = NULL, *json = NULL;
            gboolean create = !strcmp(pending->operation, "create");
            g_variant_lookup(results, "type", "&s", &type);
            g_variant_lookup(results, create ? "registration_response_json" :
                "authentication_response_json", "&s", &json);
            if (code == 0 && !g_strcmp0(type, "publicKey") && valid_response(json, create))
                finish(pending, TRUE, NULL, json, FALSE);
            else
                finish(pending, FALSE, code == 0 ? "DataError" :
                    code == 1 ? "NotAllowedError" : "UnknownError", NULL, FALSE);
            g_variant_unref(results);
        }
    }
    pending_unref(pending);
}

static void method_returned(GObject *source, GAsyncResult *result, gpointer data)
{
    Pending *pending = data;
    GVariant *value = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, NULL);
    if (!pending->done) {
        if (!value) {
            finish(pending, FALSE, "NotSupportedError", NULL, TRUE);
        } else {
            const char *path;
            g_variant_get(value, "(&o)", &path);
            if (strcmp(path, pending->path)) {
                g_dbus_connection_call(pending->connection, PORTAL_NAME, path, REQUEST_IFACE,
                    "Close", NULL, NULL, G_DBUS_CALL_FLAGS_NO_AUTO_START, 3000, NULL, NULL, NULL);
                finish(pending, FALSE, "UnknownError", NULL, TRUE);
            }
        }
    }
    if (value)
        g_variant_unref(value);
    pending_unref(pending);
}

static char *capability_json(GVariant *properties)
{
    const char *portal_keys[] = {NULL, NULL, "HybridTransport",
        "PasskeyPlatformAuthenticator", "UserVerifyingPlatformAuthenticator"};
    const char *keys[] = {"conditionalCreate", "conditionalGet", "hybridTransport",
        "passkeyPlatformAuthenticator", "userVerifyingPlatformAuthenticator"};
    JsonBuilder *builder = json_builder_new();
    json_builder_begin_object(builder);
    for (guint i = 0; i < G_N_ELEMENTS(keys); ++i) {
        gboolean supported = FALSE;
        if (properties && portal_keys[i])
            g_variant_lookup(properties, portal_keys[i], "b", &supported);
        json_builder_set_member_name(builder, keys[i]);
        json_builder_add_boolean_value(builder, supported);
    }
    json_builder_set_member_name(builder, "relatedOrigins");
    json_builder_add_boolean_value(builder, FALSE);
    json_builder_end_object(builder);
    JsonNode *root = json_builder_get_root(builder);
    JsonGenerator *generator = json_generator_new();
    json_generator_set_root(generator, root);
    char *json = json_generator_to_data(generator, NULL);
    g_object_unref(generator);
    json_node_free(root);
    g_object_unref(builder);
    return json;
}

static void unavailable(Pending *pending)
{
    if (!strcmp(pending->operation, "capabilities")) {
        char *json = capability_json(NULL);
        finish(pending, TRUE, NULL, json, FALSE);
        g_free(json);
    } else {
        finish(pending, FALSE, "NotSupportedError", NULL, FALSE);
    }
}

static void properties_returned(GObject *source, GAsyncResult *result, gpointer data)
{
    Pending *pending = data;
    GVariant *value = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, NULL);
    if (pending->done)
        goto out;
    if (!value) {
        unavailable(pending);
        goto out;
    }
    GVariant *properties;
    g_variant_get(value, "(@a{sv})", &properties);
    guint32 version = 0;
    gboolean available = g_variant_lookup(properties, "version", "u", &version) && version > 0;
    if (!strcmp(pending->operation, "capabilities")) {
        char *json = capability_json(available ? properties : NULL);
        finish(pending, TRUE, NULL, json, FALSE);
        g_free(json);
        g_variant_unref(properties);
        goto out;
    }
    g_variant_unref(properties);
    if (!available) {
        unavailable(pending);
        goto out;
    }

    const char *unique = g_dbus_connection_get_unique_name(pending->connection);
    char *sender = g_strdup(unique && *unique == ':' ? unique + 1 : unique);
    if (!sender) {
        finish(pending, FALSE, "UnknownError", NULL, FALSE);
        goto out;
    }
    for (char *p = sender; *p; ++p)
        if (*p == '.') *p = '_';
    pending->token = g_uuid_string_random();
    for (char *p = pending->token; *p; ++p)
        if (*p == '-') *p = '_';
    pending->path = g_strdup_printf(PORTAL_PATH "/request/%s/%s", sender, pending->token);
    g_free(sender);
    pending->subscription = g_dbus_connection_signal_subscribe(pending->connection,
        PORTAL_NAME, REQUEST_IFACE, "Response", pending->path, NULL, G_DBUS_SIGNAL_FLAGS_NONE,
        response_received, pending_ref(pending), pending_unref);

    GVariantBuilder options;
    g_variant_builder_init(&options, G_VARIANT_TYPE_VARDICT);
    g_variant_builder_add(&options, "{sv}", "handle_token", g_variant_new_string(pending->token));
    gboolean create = !strcmp(pending->operation, "create");
    if (create) {
        g_variant_builder_add(&options, "{sv}", "public_key", g_variant_new_string(pending->json));
    } else {
        GVariantBuilder public_key;
        g_variant_builder_init(&public_key, G_VARIANT_TYPE_VARDICT);
        g_variant_builder_add(&public_key, "{sv}", "request_json", g_variant_new_string(pending->json));
        g_variant_builder_add(&options, "{sv}", "public_key", g_variant_builder_end(&public_key));
    }
    GVariant *arguments = create
        ? g_variant_new("(sss@a{sv})", pending->portal->parent, pending->origin, "publicKey",
            g_variant_builder_end(&options))
        : g_variant_new("(ss@a{sv})", pending->portal->parent, pending->origin,
            g_variant_builder_end(&options));
    pending->submitted = TRUE;
    g_dbus_connection_call(pending->connection, PORTAL_NAME, PORTAL_PATH, CREDENTIAL_IFACE,
        create ? "CreateCredential" : "GetCredential", arguments, G_VARIANT_TYPE("(o)"),
        G_DBUS_CALL_FLAGS_NONE, 5000, pending->cancellable, method_returned, pending_ref(pending));
out:
    if (value)
        g_variant_unref(value);
    pending_unref(pending);
}

static void bus_connected(GObject *source, GAsyncResult *result, gpointer data)
{
    Pending *pending = data;
    const char *address = g_getenv("ORIEL_WEBVIEW_CREDENTIAL_BUS_ADDRESS");
    GDBusConnection *connection = address && *address
        ? g_dbus_connection_new_for_address_finish(result, NULL) : g_bus_get_finish(result, NULL);
    if (pending->done) {
        g_clear_object(&connection);
    } else if (!connection) {
        unavailable(pending);
    } else {
        pending->connection = connection;
        g_dbus_connection_set_exit_on_close(connection, FALSE);
        g_dbus_connection_call(connection, PORTAL_NAME, PORTAL_PATH,
            "org.freedesktop.DBus.Properties", "GetAll", g_variant_new("(s)", CREDENTIAL_IFACE),
            G_VARIANT_TYPE("(a{sv})"), G_DBUS_CALL_FLAGS_NONE, 5000,
            pending->cancellable, properties_returned, pending_ref(pending));
    }
    pending_unref(pending);
}

/* Recheck the originating document in the web process before opening any
 * system UI. An earlier request may arrive after a same-origin navigation. */
static void document_verified(GObject *source, GAsyncResult *result, gpointer data)
{
    Pending *pending = data;
    WebKitUserMessage *message = webkit_web_view_send_message_to_page_finish(
        WEBKIT_WEB_VIEW(source), result, NULL);
    if (pending->done)
        goto out;

    GVariant *parameters = message ? webkit_user_message_get_parameters(message) : NULL;
    gboolean verified = FALSE;
    if (message && !strcmp(webkit_user_message_get_name(message), "oriel.webauthn.verified") &&
        parameters && g_variant_is_of_type(parameters, G_VARIANT_TYPE("(b)")))
        g_variant_get(parameters, "(b)", &verified);
    if (!verified) {
        finish(pending, FALSE, "AbortError", NULL, FALSE);
        goto out;
    }

    const char *address = g_getenv("ORIEL_WEBVIEW_CREDENTIAL_BUS_ADDRESS");
    if (address && *address)
        g_dbus_connection_new_for_address(address,
            G_DBUS_CONNECTION_FLAGS_AUTHENTICATION_CLIENT | G_DBUS_CONNECTION_FLAGS_MESSAGE_BUS_CONNECTION,
            NULL, pending->cancellable, bus_connected, pending_ref(pending));
    else
        g_bus_get(G_BUS_TYPE_SESSION, pending->cancellable, bus_connected, pending_ref(pending));
out:
    g_clear_object(&message);
    pending_unref(pending);
}

OrielPasskeyPortal *oriel_passkey_portal_new(WebKitWebView *view, const char *parent_window)
{
    OrielPasskeyPortal *portal = g_new0(OrielPasskeyPortal, 1);
    portal->references = 1;
    portal->view = g_object_ref(view);
    portal->parent = g_strdup(parent_window);
    return portal;
}

void oriel_passkey_portal_set_parent(OrielPasskeyPortal *portal, const char *parent_window)
{
    g_free(portal->parent);
    portal->parent = g_strdup(parent_window);
}

void oriel_passkey_portal_cancel(OrielPasskeyPortal *portal)
{
    if (portal && portal->pending)
        finish(portal->pending, FALSE, "AbortError", NULL, TRUE);
    if (portal && portal->capabilities)
        finish(portal->capabilities, FALSE, "AbortError", NULL, TRUE);
}

void oriel_passkey_portal_free(OrielPasskeyPortal *portal)
{
    if (!portal)
        return;
    portal->closed = TRUE;
    oriel_passkey_portal_cancel(portal);
    portal_unref(portal);
}

gboolean oriel_passkey_portal_message(OrielPasskeyPortal *portal, WebKitUserMessage *message)
{
    if (strcmp(webkit_user_message_get_name(message), "oriel.webauthn"))
        return FALSE;
    GVariant *parameters = webkit_user_message_get_parameters(message);
    if (portal->closed || !parameters ||
        !g_variant_is_of_type(parameters, G_VARIANT_TYPE("(tsss)"))) {
        reply(message, FALSE, "TypeError", NULL);
        return TRUE;
    }
    guint64 identifier;
    const char *origin, *operation, *json;
    g_variant_get(parameters, "(t&s&s&s)", &identifier, &origin, &operation, &json);
    if (!strcmp(operation, "cancel")) {
        if (portal->pending && portal->pending->identifier == identifier)
            finish(portal->pending, FALSE, "AbortError", NULL, TRUE);
        if (portal->capabilities && portal->capabilities->identifier == identifier)
            finish(portal->capabilities, FALSE, "AbortError", NULL, TRUE);
        reply(message, TRUE, NULL, "{}");
        return TRUE;
    }
    if (strcmp(operation, "get") && strcmp(operation, "create") && strcmp(operation, "capabilities")) {
        reply(message, FALSE, "NotSupportedError", NULL);
        return TRUE;
    }
    gboolean capabilities = !strcmp(operation, "capabilities");
    if (capabilities ? portal->capabilities != NULL : portal->pending != NULL) {
        reply(message, FALSE, "NotAllowedError", NULL);
        return TRUE;
    }
    char *claimed = origin_for_uri(origin, TRUE);
    char *current = origin_for_uri(webkit_web_view_get_uri(portal->view), FALSE);
    gboolean same_origin = claimed && current && !strcmp(claimed, current);
    g_free(current);
    if (!same_origin) {
        g_free(claimed);
        reply(message, FALSE, "SecurityError", NULL);
        return TRUE;
    }
    guint timeout = 60000;
    const char *error = NULL;
    char *options = capabilities ? g_strdup("{}") :
        prepare_options(json, claimed, !strcmp(operation, "create"), &timeout, &error);
    if (!options) {
        g_free(claimed);
        reply(message, FALSE, error, NULL);
        return TRUE;
    }

    Pending *pending = g_new0(Pending, 1);
    pending->references = 1;
    pending->portal = portal_ref(portal);
    pending->message = g_object_ref(message);
    pending->cancellable = g_cancellable_new();
    pending->identifier = identifier;
    pending->origin = claimed;
    pending->operation = g_strdup(operation);
    pending->json = options;
    if (capabilities)
        portal->capabilities = pending;
    else
        portal->pending = pending;
    pending->timeout = g_timeout_add_full(G_PRIORITY_DEFAULT, timeout, expired,
        pending_ref(pending), pending_unref);
    WebKitUserMessage *verification = webkit_user_message_new("oriel.webauthn.verify",
        g_variant_new("(t)", identifier));
    g_object_ref_sink(verification);
    webkit_web_view_send_message_to_page(portal->view, verification, pending->cancellable,
        document_verified, pending_ref(pending));
    g_object_unref(verification);
    return TRUE;
}
