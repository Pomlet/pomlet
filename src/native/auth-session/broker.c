/* Standard browser authentication with IPC-only URLs and callbacks. */
#include "protocol.h"
#include <gio/gio.h>
#include <gio/gdesktopappinfo.h>
#include <glib-unix.h>
#include <fcntl.h>
#include <signal.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/prctl.h>
#include <unistd.h>

#define APP_NAME "org.pomlet.Authentication"
#define APP_PATH "/org/pomlet/Authentication"
#define PORTAL_NAME "org.freedesktop.portal.Desktop"
#define PORTAL_PATH "/org/freedesktop/portal/desktop"
#define REQUEST_IFACE "org.freedesktop.portal.Request"

typedef struct Client {
    guint references;
    gboolean closed, used, started, submitted;
    guint32 identifier;
    GSocket *socket;
    GSource *input_source, *output_source;
    GByteArray *input, *output;
    GCancellable *cancellable;
    guint subscription, timeout;
    char *scheme, *request_path;
} Client;

static GDBusConnection *bus;
static GMainLoop *loop;
static GList *clients;
static Client *active;
static gboolean serving;

static void client_close(Client *client);
static gboolean flush_output(GSocket *socket, GIOCondition condition, gpointer data);

static Client *client_ref(Client *client)
{
    client->references++;
    return client;
}

static void client_unref(gpointer data)
{
    Client *client = data;
    if (--client->references) return;
    g_clear_object(&client->socket);
    g_clear_object(&client->cancellable);
    g_byte_array_unref(client->input);
    g_byte_array_unref(client->output);
    g_free(client->scheme);
    g_free(client->request_path);
    g_free(client);
}

static guint32 read_u32(const guint8 *data)
{
    guint32 value;
    memcpy(&value, data, 4);
    return GUINT32_FROM_BE(value);
}

static void send_frame(Client *client, guint32 opcode, const void *payload, gsize length)
{
    if (client->closed) return;
    if (length > OA_MAX_PAYLOAD || client->output->len + length + 12 > OA_MAX_PAYLOAD + 32) {
        client_close(client);
        return;
    }
    guint32 header[] = {GUINT32_TO_BE(length), GUINT32_TO_BE(opcode),
        GUINT32_TO_BE(client->identifier)};
    g_byte_array_append(client->output, (guint8 *)header, sizeof(header));
    g_byte_array_append(client->output, payload, length);
    if (!client->output_source) {
        client->output_source = g_socket_create_source(client->socket, G_IO_OUT, NULL);
        g_source_set_callback(client->output_source, G_SOURCE_FUNC(flush_output),
            client_ref(client), client_unref);
        g_source_attach(client->output_source, NULL);
    }
}

static void started(Client *client, guint32 status)
{
    if (client->started) return;
    client->started = TRUE;
    guint32 value = GUINT32_TO_BE(status);
    send_frame(client, OA_STARTED, &value, sizeof(value));
}

static void clear_request(Client *client, gboolean close_portal)
{
    if (active == client) active = NULL;
    if (close_portal && client->submitted && client->request_path)
        g_dbus_connection_call(bus, PORTAL_NAME, client->request_path, REQUEST_IFACE,
            "Close", NULL, NULL, G_DBUS_CALL_FLAGS_NO_AUTO_START, 3000, NULL, NULL, NULL);
    client->submitted = FALSE;
    if (client->cancellable) g_cancellable_cancel(client->cancellable);
    if (client->subscription) {
        g_dbus_connection_signal_unsubscribe(bus, client->subscription);
        client->subscription = 0;
    }
    if (client->timeout) {
        g_source_remove(client->timeout);
        client->timeout = 0;
    }
}

static void cancel(Client *client)
{
    if (active != client) return;
    gboolean reported = client->started;
    clear_request(client, TRUE);
    if (reported) {
        guint32 value = GUINT32_TO_BE(1);
        send_frame(client, OA_COMPLETE, &value, sizeof(value));
    } else {
        started(client, OA_START_UNAVAILABLE);
    }
}

static gboolean expired(gpointer data)
{
    Client *client = data;
    client->timeout = 0;
    cancel(client);
    return G_SOURCE_REMOVE;
}

static void client_close(Client *client)
{
    if (client->closed) return;
    client->closed = TRUE;
    clear_request(client, TRUE);
    if (client->input_source) {
        g_source_destroy(client->input_source);
        g_source_unref(client->input_source);
        client->input_source = NULL;
    }
    if (client->output_source) {
        g_source_destroy(client->output_source);
        g_source_unref(client->output_source);
        client->output_source = NULL;
    }
    g_socket_close(client->socket, NULL);
    clients = g_list_remove(clients, client);
    client_unref(client);
    if (!serving && !clients) g_main_loop_quit(loop);
}

static gboolean flush_output(GSocket *socket, GIOCondition condition, gpointer data)
{
    Client *client = client_ref(data);
    GError *error = NULL;
    gssize written = g_socket_send(socket, (char *)client->output->data,
        client->output->len, NULL, &error);
    if (written > 0) g_byte_array_remove_range(client->output, 0, written);
    else if (!g_error_matches(error, G_IO_ERROR, G_IO_ERROR_WOULD_BLOCK)) client_close(client);
    g_clear_error(&error);
    if (!client->closed && !client->output->len) {
        GSource *source = client->output_source;
        client->output_source = NULL;
        g_source_destroy(source);
        g_source_unref(source);
    }
    gboolean keep = !client->closed && client->output_source;
    client_unref(client);
    return keep ? G_SOURCE_CONTINUE : G_SOURCE_REMOVE;
}

static gboolean valid_text(const guint8 *data, gsize length)
{
    return length && !memchr(data, 0, length) && g_utf8_validate((char *)data, length, NULL);
}

static gboolean valid_scheme(const char *scheme)
{
    if (!scheme || !g_ascii_isalpha(*scheme) || strlen(scheme) > 128) return FALSE;
    for (const char *p = scheme; *p; p++)
        if (!g_ascii_isalnum(*p) && *p != '+' && *p != '-' && *p != '.') return FALSE;
    const char *reserved[] = {"http", "https", "file", "data", "javascript", "about", "mailto", "ftp", "ws", "wss"};
    for (guint i = 0; i < G_N_ELEMENTS(reserved); i++)
        if (!g_ascii_strcasecmp(scheme, reserved[i])) return FALSE;
    return TRUE;
}

static gboolean callback_registered(const char *scheme)
{
    GAppInfo *application = g_app_info_get_default_for_uri_scheme(scheme);
    gboolean valid = application && G_IS_DESKTOP_APP_INFO(application) &&
        !g_strcmp0(g_app_info_get_id(application), APP_NAME ".desktop") &&
        g_desktop_app_info_get_boolean(G_DESKTOP_APP_INFO(application), "DBusActivatable");
    char *command = valid ? g_desktop_app_info_get_string(G_DESKTOP_APP_INFO(application), "Exec") : NULL;
    valid = valid && command && !strchr(command, '%');
    g_free(command);
    g_clear_object(&application);
    return valid;
}

static void portal_response(GDBusConnection *connection, const char *sender, const char *path,
    const char *interface, const char *signal, GVariant *parameters, gpointer data)
{
    Client *client = client_ref(data);
    if (active == client && !client->closed) {
        guint32 status = 2;
        if (g_variant_is_of_type(parameters, G_VARIANT_TYPE("(ua{sv})")))
            g_variant_get_child(parameters, 0, "u", &status);
        if (!status) started(client, OA_START_OK);
        else cancel(client);
    }
    client_unref(client);
}

static void opened(GObject *source, GAsyncResult *result, gpointer data)
{
    Client *client = data;
    GVariant *value = g_dbus_connection_call_finish(bus, result, NULL);
    if (active == client && !client->closed) {
        const char *path = NULL;
        if (value) g_variant_get(value, "(&o)", &path);
        if (!path || strcmp(path, client->request_path)) cancel(client);
    }
    g_clear_pointer(&value, g_variant_unref);
    client_unref(client);
}

static gboolean begin(Client *client, const guint8 *data, gsize length, guint32 identifier)
{
    if (client->used || length < 20 || !identifier) return FALSE;
    client->used = TRUE;
    client->identifier = identifier;
    guint32 version = read_u32(data), flags = read_u32(data + 4);
    guint32 parent = read_u32(data + 8), url_length = read_u32(data + 12), scheme_length = read_u32(data + 16);
    if (version != OA_VERSION || flags & ~OA_FLAG_EPHEMERAL ||
        (guint64)url_length + scheme_length + 20 != length ||
        !valid_text(data + 20, url_length) ||
        !valid_text(data + 20 + url_length, scheme_length)) {
        started(client, OA_START_INVALID);
        return TRUE;
    }
    char *url = g_strndup((char *)data + 20, url_length);
    client->scheme = g_strndup((char *)data + 20 + url_length, scheme_length);
    GUri *uri = g_uri_parse(url, G_URI_FLAGS_NONE, NULL);
    gboolean valid = uri && !g_strcmp0(g_uri_get_scheme(uri), "https") &&
        g_uri_get_host(uri) && *g_uri_get_host(uri) && !g_uri_get_userinfo(uri) && valid_scheme(client->scheme);
    if (uri) g_uri_unref(uri);
    if (!valid || flags || active) {
        started(client, !valid ? OA_START_INVALID : flags ? OA_START_EPHEMERAL_UNSUPPORTED : OA_START_BUSY);
        g_free(url);
        return TRUE;
    }
    char *normalized = g_ascii_strdown(client->scheme, -1);
    g_free(client->scheme);
    client->scheme = normalized;
    if (!callback_registered(client->scheme)) {
        started(client, OA_START_UNAVAILABLE);
        g_free(url);
        return TRUE;
    }

    active = client;
    client->cancellable = g_cancellable_new();
    const char *unique = g_dbus_connection_get_unique_name(bus);
    char *name = g_strdup(unique + 1);
    for (char *p = name; *p; p++) if (*p == '.') *p = '_';
    char *token = g_uuid_string_random();
    for (char *p = token; *p; p++) if (*p == '-') *p = '_';
    client->request_path = g_strdup_printf(PORTAL_PATH "/request/%s/%s", name, token);
    g_free(name);
    client->subscription = g_dbus_connection_signal_subscribe(bus, PORTAL_NAME,
        REQUEST_IFACE, "Response", client->request_path, NULL, G_DBUS_SIGNAL_FLAGS_NONE,
        portal_response, client_ref(client), client_unref);
    client->timeout = g_timeout_add_full(G_PRIORITY_DEFAULT, 600000, expired,
        client_ref(client), client_unref);
    GVariantBuilder options;
    g_variant_builder_init(&options, G_VARIANT_TYPE_VARDICT);
    g_variant_builder_add(&options, "{sv}", "handle_token", g_variant_new_string(token));
    g_variant_builder_add(&options, "{sv}", "ask", g_variant_new_boolean(FALSE));
    char *anchor = parent ? g_strdup_printf("x11:%x", parent) : g_strdup("");
    client->submitted = TRUE;
    g_dbus_connection_call(bus, PORTAL_NAME, PORTAL_PATH, "org.freedesktop.portal.OpenURI",
        "OpenURI", g_variant_new("(ss@a{sv})", anchor, url, g_variant_builder_end(&options)),
        G_VARIANT_TYPE("(o)"), G_DBUS_CALL_FLAGS_NONE, 5000, client->cancellable, opened, client_ref(client));
    g_free(anchor);
    g_free(token);
    g_free(url);
    return TRUE;
}

static gboolean receive_input(GSocket *socket, GIOCondition condition, gpointer data)
{
    Client *client = client_ref(data);
    guint8 buffer[8192];
    for (guint batch = 0; batch < 8 && !client->closed; batch++) {
        GError *error = NULL;
        gssize count = g_socket_receive(socket, (char *)buffer, sizeof(buffer), NULL, &error);
        if (count > 0) g_byte_array_append(client->input, buffer, count);
        else {
            if (!count || !g_error_matches(error, G_IO_ERROR, G_IO_ERROR_WOULD_BLOCK)) client_close(client);
            g_clear_error(&error);
            break;
        }
        while (!client->closed && client->input->len >= 12) {
            guint32 length = read_u32(client->input->data), opcode = read_u32(client->input->data + 4);
            guint32 identifier = read_u32(client->input->data + 8);
            if (length > OA_MAX_PAYLOAD) { client_close(client); break; }
            if (client->input->len < length + 12) break;
            gboolean valid = opcode == OA_START ? begin(client, client->input->data + 12, length, identifier) :
                opcode == OA_CANCEL && !length && client->used && identifier == client->identifier;
            if (valid && opcode == OA_CANCEL) cancel(client);
            if (!valid) { client_close(client); break; }
            g_byte_array_remove_range(client->input, 0, length + 12);
        }
        if (!client->closed && client->input->len > OA_MAX_PAYLOAD + 12) client_close(client);
    }
    gboolean keep = !client->closed;
    client_unref(client);
    return keep ? G_SOURCE_CONTINUE : G_SOURCE_REMOVE;
}

static gboolean add_client(GSocket *socket)
{
    GCredentials *credentials = g_socket_get_credentials(socket, NULL);
    gboolean same_user = credentials && g_credentials_get_unix_user(credentials, NULL) == geteuid();
    g_clear_object(&credentials);
    if (!same_user || g_list_length(clients) >= 16) return FALSE;
    Client *client = g_new0(Client, 1);
    client->references = 1;
    client->socket = g_object_ref(socket);
    client->input = g_byte_array_new();
    client->output = g_byte_array_new();
    g_socket_set_blocking(socket, FALSE);
    clients = g_list_prepend(clients, client);
    client->input_source = g_socket_create_source(socket, G_IO_IN | G_IO_HUP | G_IO_ERR, NULL);
    g_source_set_callback(client->input_source, G_SOURCE_FUNC(receive_input), client_ref(client), client_unref);
    g_source_attach(client->input_source, NULL);
    return TRUE;
}

static gboolean accept_client(GSocket *listener, GIOCondition condition, gpointer data)
{
    for (guint i = 0; i < 8; i++) {
        GSocket *socket = g_socket_accept(listener, NULL, NULL);
        if (!socket) break;
        add_client(socket);
        g_object_unref(socket);
    }
    return G_SOURCE_CONTINUE;
}

/* A callback that no session of this broker takes, offered to the brokers queued for the name. */
typedef struct Forward {
    GDBusMethodInvocation *invocation;
    const char *error_name, *error_message;
    char **peers;
    guint next;
} Forward;

static void forward_finish(Forward *forward, gboolean taken)
{
    if (taken) g_dbus_method_invocation_return_value(forward->invocation, NULL);
    else g_dbus_method_invocation_return_dbus_error(forward->invocation, forward->error_name, forward->error_message);
    g_strfreev(forward->peers);
    g_free(forward);
}

static void forward_next(Forward *forward);

static void forwarded(GObject *source, GAsyncResult *result, gpointer data)
{
    GVariant *value = g_dbus_connection_call_finish(bus, result, NULL);
    if (value) {
        g_variant_unref(value);
        forward_finish(data, TRUE);
    } else {
        forward_next(data);
    }
}

static void forward_next(Forward *forward)
{
    const char *peer = forward->peers ? forward->peers[forward->next] : NULL;
    if (!peer) {
        forward_finish(forward, FALSE);
        return;
    }
    forward->next++;
    g_dbus_connection_call(bus, peer, APP_PATH, "org.freedesktop.Application", "Open",
        g_dbus_method_invocation_get_parameters(forward->invocation), NULL,
        G_DBUS_CALL_FLAGS_NO_AUTO_START, 3000, NULL, forwarded, forward);
}

static void listed(GObject *source, GAsyncResult *result, gpointer data)
{
    Forward *forward = data;
    GVariant *value = g_dbus_connection_call_finish(bus, result, NULL);
    if (value) {
        g_variant_get(value, "(^as)", &forward->peers);
        g_variant_unref(value);
    }
    /* Only the owner of the name forwards, so a forwarded callback goes no further. */
    if (forward->peers && forward->peers[0] && !strcmp(forward->peers[0], g_dbus_connection_get_unique_name(bus))) {
        forward->next = 1;
        forward_next(forward);
    } else {
        forward_finish(forward, FALSE);
    }
}

static void forward(GDBusMethodInvocation *invocation, const char *error_name, const char *error_message)
{
    Forward *forward = g_new0(Forward, 1);
    forward->invocation = invocation;
    forward->error_name = error_name;
    forward->error_message = error_message;
    g_dbus_connection_call(bus, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
        "ListQueuedOwners", g_variant_new("(s)", APP_NAME), G_VARIANT_TYPE("(as)"),
        G_DBUS_CALL_FLAGS_NONE, 3000, NULL, listed, forward);
}

static void application_open(GDBusConnection *connection, const char *sender, const char *path,
    const char *interface, const char *method, GVariant *parameters,
    GDBusMethodInvocation *invocation, gpointer data)
{
    if (g_variant_get_size(parameters) > OA_MAX_PAYLOAD + 1024) {
        g_dbus_method_invocation_return_dbus_error(invocation, APP_NAME ".InvalidCallback", "Callback is too large");
        return;
    }
    if (!active) {
        forward(invocation, APP_NAME ".NoSession", "No active authentication session");
        return;
    }
    char **uris;
    GVariant *platform;
    g_variant_get(parameters, "(^as@a{sv})", &uris, &platform);
    gboolean valid = g_strv_length(uris) == 1 && strlen(uris[0]) <= OA_MAX_PAYLOAD - 4;
    char *scheme = valid ? g_uri_parse_scheme(uris[0]) : NULL;
    valid = valid && scheme && !g_ascii_strcasecmp(scheme, active->scheme);
    if (valid) {
        Client *client = client_ref(active);
        clear_request(client, TRUE);
        started(client, OA_START_OK);
        GByteArray *payload = g_byte_array_new();
        guint32 status = 0;
        g_byte_array_append(payload, (guint8 *)&status, 4);
        g_byte_array_append(payload, (guint8 *)uris[0], strlen(uris[0]));
        send_frame(client, OA_COMPLETE, payload->data, payload->len);
        g_byte_array_unref(payload);
        client_unref(client);
        g_dbus_method_invocation_return_value(invocation, NULL);
    } else {
        forward(invocation, APP_NAME ".InvalidCallback", "Callback does not match active session");
    }
    g_free(scheme);
    g_strfreev(uris);
    g_variant_unref(platform);
}

static gboolean stop(gpointer data)
{
    g_main_loop_quit(loop);
    return G_SOURCE_CONTINUE;
}

int main(int argc, char **argv)
{
    struct rlimit no_core = {0, 0};
    setrlimit(RLIMIT_CORE, &no_core);
    signal(SIGPIPE, SIG_IGN);
    gboolean check = argc == 2 && !strcmp(argv[1], "--check-runtime");
    gboolean callback_service = argc == 2 && !strcmp(argv[1], "--callback-service");
    serving = argc == 2 && !strcmp(argv[1], "--serve");
    if (argc != 1 && !serving && !check && !callback_service) return 2;
    // A serving broker is shared by sessions and stopped by the last one, so only one that serves a
    // single client ends with its parent.
    if (argc == 1) {
        pid_t parent = getppid();
        if (parent == 1 || prctl(PR_SET_PDEATHSIG, SIGTERM) || getppid() != parent) return 2;
    }
    const char *address = g_getenv("POMLET_AUTH_BUS_ADDRESS");
    bus = address && *address ? g_dbus_connection_new_for_address_sync(address,
        G_DBUS_CONNECTION_FLAGS_AUTHENTICATION_CLIENT | G_DBUS_CONNECTION_FLAGS_MESSAGE_BUS_CONNECTION,
        NULL, NULL, NULL) : g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, NULL);
    if (!bus) return 2;
    g_dbus_connection_set_exit_on_close(bus, FALSE);
    if (check) { g_object_unref(bus); return 0; }
    GVariant *ownership = g_dbus_connection_call_sync(bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
        "org.freedesktop.DBus", "RequestName", g_variant_new("(su)", APP_NAME, callback_service ? 4u : 0u),
        G_VARIANT_TYPE("(u)"), G_DBUS_CALL_FLAGS_NONE, 5000, NULL, NULL);
    guint32 code = 0;
    if (ownership) { g_variant_get(ownership, "(u)", &code); g_variant_unref(ownership); }
    if (code == 3) return 3;
    if (code != 1 && code != 2 && code != 4) return 2;
    const char *xml = "<node><interface name='org.freedesktop.Application'><method name='Open'>"
        "<arg type='as' direction='in'/><arg type='a{sv}' direction='in'/></method></interface></node>";
    GDBusNodeInfo *info = g_dbus_node_info_new_for_xml(xml, NULL);
    static const GDBusInterfaceVTable vtable = {.method_call = application_open};
    guint registration = g_dbus_connection_register_object(bus, APP_PATH, info->interfaces[0], &vtable, NULL, NULL, NULL);
    g_dbus_node_info_unref(info);
    if (!registration) return 2;
    GSocket *socket = callback_service ? NULL : g_socket_new_from_fd(3, NULL);
    if (!callback_service && (!socket || g_socket_get_family(socket) != G_SOCKET_FAMILY_UNIX)) return 2;
    if (socket) {
        g_socket_set_blocking(socket, FALSE);
        fcntl(3, F_SETFD, FD_CLOEXEC);
    }
    loop = g_main_loop_new(NULL, FALSE);
    GSource *listener = NULL;
    if (serving) {
        listener = g_socket_create_source(socket, G_IO_IN, NULL);
        g_source_set_callback(listener, G_SOURCE_FUNC(accept_client), NULL, NULL);
        g_source_attach(listener, NULL);
    } else if (!callback_service && !add_client(socket)) return 2;
    guint terminate = g_unix_signal_add(SIGTERM, stop, NULL);
    guint interrupt = g_unix_signal_add(SIGINT, stop, NULL);
    guint idle = callback_service ? g_timeout_add_seconds(5, stop, NULL) : 0;
    g_print("POMLET_AUTH_SESSION_READY\n");
    g_main_loop_run(loop);
    if (listener) { g_source_destroy(listener); g_source_unref(listener); }
    while (clients) client_close(clients->data);
    g_source_remove(terminate);
    g_source_remove(interrupt);
    if (idle) g_source_remove(idle);
    g_dbus_connection_unregister_object(bus, registration);
    g_clear_object(&socket);
    g_main_loop_unref(loop);
    g_object_unref(bus);
    return 0;
}
