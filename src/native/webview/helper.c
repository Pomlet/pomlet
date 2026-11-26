/* Native WebKit host. A connected fd 3 serves one fixture; --serve accepts
 * private clients on a listening fd 3. Navigation data stays off argv/logs.
 * The GTK main context owns views and shared network sessions. */
#include "protocol.h"
#include "passkey-portal.h"
#include <gtk/gtk.h>
#include <gdk/x11/gdkx.h>
#ifdef GDK_WINDOWING_WAYLAND
#include <gdk/wayland/gdkwayland.h>
#endif
#include <webkit/webkit.h>
#include <X11/Xlib.h>
#include <glib-unix.h>
#include <signal.h>
#include <sys/socket.h>
#include <sys/prctl.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <stdio.h>
#include <math.h>

typedef struct Store {
    char *key;
    WebKitNetworkSession *session;
    guint references;
    guint64 created;
    gboolean ephemeral;
} Store;

typedef struct Client {
    guint references, identifier, records, render_records;
    pid_t peer;
    gboolean closed;
    GSocket *connection;
    GSource *input_source, *output_source;
    GByteArray *input;
    GQueue output;
    gsize output_offset, output_bytes;
    GtkWidget *window;
    /* The view has a window of its own instead of an embedding parent (DW_CREATE parent 0). */
    gboolean own_window;
    char *exported; /* xdg-foreign handle of the own window while it is mapped on Wayland */
    Display *embedded_display;
    Window embedded_child;
    WebKitWebView *view;
    OrielPasskeyPortal *passkeys;
    GtkEventController *input_controller;
    GCancellable *diagnostic_cancellable;
    guint diagnostic_timeout;
    GCancellable *clear_cancellable;
    guint32 clear_identifier;
    gboolean clear_pending;
    GHashTable *policies;
    guint32 next_policy, requested_navigation, active_navigation;
    Store *store;
} Client;

struct pending_policy {
    WebKitPolicyDecision *decision;
    guint timeout;
    guint32 id;
    Client *client;
};

static GMainLoop *loop;
static GList *clients;
static GHashTable *stores;
static const char *data_directory;
static gboolean server_mode;
static guint next_client;
static int result;

static void record_engine_status(Client *, guint, guint, gint);
static void client_close(Client *, int);
static Client *client_ref(Client *client) { ++client->references; return client; }

static void client_unref(Client *client);
static gboolean diagnostic_snapshot(gpointer);
static gboolean flush_output(GSocket *, GIOCondition, gpointer);
static gboolean receive_input(GSocket *, GIOCondition, gpointer);
static gboolean decide_policy(WebKitWebView *, WebKitPolicyDecision *, WebKitPolicyDecisionType, gpointer);
static void load_changed(WebKitWebView *, WebKitLoadEvent, gpointer);
static gboolean load_failed_tls(WebKitWebView *, const char *, GTlsCertificate *, GTlsCertificateFlags, gpointer);
static void web_process_terminated(WebKitWebView *, WebKitWebProcessTerminationReason, gpointer);
static gboolean load_failed(WebKitWebView *, WebKitLoadEvent, const char *, GError *, gpointer);
static void anchor_surface(GdkSurface *, int, int, gpointer);
static void own_window_mapped(GtkWidget *, gpointer);
static void own_window_unmapped(GtkWidget *, gpointer);

static guint32 read_u32(const guint8 *p)
{
    guint32 value;
    memcpy(&value, p, sizeof(value));
    return GUINT32_FROM_BE(value);
}

static void store_free(gpointer data)
{
    Store *store = data;
    g_object_unref(store->session);
    g_free(store->key);
    g_free(store);
}

static Store *store_acquire(Client *client, gboolean persistent, guint64 identifier)
{
    if ((persistent != FALSE && persistent != TRUE) ||
        (persistent && identifier) || (!persistent && !identifier))
        return NULL;
    char *key = persistent ? g_strdup("default") :
        g_strdup_printf("%d:%" G_GUINT64_FORMAT, client->peer, identifier);
    Store *store = g_hash_table_lookup(stores, key);
    if (!store) {
        if (g_hash_table_size(stores) >= 64 || (persistent && !data_directory)) {
            g_free(key);
            return NULL;
        }
        store = g_new0(Store, 1);
        store->created = g_get_real_time();
        store->ephemeral = !persistent;
        store->key = g_strdup(key);
        if (persistent) {
            char *data_path = g_build_filename(data_directory, "data", NULL);
            char *cache_path = g_build_filename(data_directory, "cache", NULL);
            if (g_mkdir_with_parents(data_path, 0700) || g_mkdir_with_parents(cache_path, 0700)) {
                g_free(data_path); g_free(cache_path); g_free(store->key); g_free(store); g_free(key);
                return NULL;
            }
            store->session = webkit_network_session_new(data_path, cache_path);
            char *cookies = g_build_filename(data_path, "cookies.sqlite3", NULL);
            webkit_cookie_manager_set_persistent_storage(webkit_network_session_get_cookie_manager(store->session),
                cookies, WEBKIT_COOKIE_PERSISTENT_STORAGE_SQLITE);
            g_free(cookies); g_free(data_path); g_free(cache_path);
        } else {
            store->session = webkit_network_session_new_ephemeral();
        }
        g_hash_table_insert(stores, key, store);
    } else {
        g_free(key);
    }
    ++store->references;
    return store;
}

static void store_release(Store *store)
{
    if (store && !--store->references)
        g_hash_table_remove(stores, store->key);
}

static void client_unref(Client *client)
{
    if (--client->references)
        return;
    g_hash_table_destroy(client->policies);
    if (client->view) g_object_unref(client->view);
    if (client->window) g_object_unref(client->window);
    if (client->diagnostic_cancellable) g_object_unref(client->diagnostic_cancellable);
    if (client->clear_cancellable) g_object_unref(client->clear_cancellable);
    store_release(client->store);
    g_queue_clear_full(&client->output, (GDestroyNotify)g_bytes_unref);
    g_byte_array_unref(client->input);
    g_object_unref(client->connection);
    g_free(client);
}

static void client_close(Client *client, int status)
{
    if (client->closed)
        return;
    client->closed = TRUE;
    if (client->passkeys) {
        oriel_passkey_portal_free(client->passkeys);
        client->passkeys = NULL;
    }
    if (client->diagnostic_timeout) {
        g_source_remove(client->diagnostic_timeout);
        client->diagnostic_timeout = 0;
    }
    if (client->diagnostic_cancellable)
        g_cancellable_cancel(client->diagnostic_cancellable);
    if (client->clear_cancellable)
        g_cancellable_cancel(client->clear_cancellable);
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
    if (client->input_controller) {
        g_signal_handlers_disconnect_by_data(client->input_controller, client);
        client->input_controller = NULL;
    }
    if (client->view) {
        g_object_set_data(G_OBJECT(client->view), "oriel-client", NULL);
        g_signal_handlers_disconnect_by_data(client->view, client);
        g_signal_handlers_disconnect_by_data(webkit_web_view_get_user_content_manager(client->view), client);
    }
    if (client->window) {
        GdkSurface *surface = gtk_native_get_surface(GTK_NATIVE(client->window));
        if (surface) g_signal_handlers_disconnect_by_data(surface, client);
        g_signal_handlers_disconnect_by_data(client->window, client);
    }
    g_clear_pointer(&client->exported, g_free);
    g_hash_table_remove_all(client->policies);
    if (client->window) {
        GtkWidget *window = client->window;
        GdkDisplay *display = g_object_ref(gtk_widget_get_display(window));
        gboolean x11 = GDK_IS_X11_DISPLAY(display);
        client->window = NULL;
        /* Cocoa may already have destroyed the foreign parent. Keep the
         * error trap through finalization too: GtkWindow's final unref can
         * flush X requests queued while its surface was still embedded. */
        G_GNUC_BEGIN_IGNORE_DEPRECATIONS
        if (x11) gdk_x11_display_error_trap_push(display);
        gtk_window_destroy(GTK_WINDOW(window));
        g_object_unref(window);
        gdk_display_sync(display);
        if (x11) gdk_x11_display_error_trap_pop_ignored(display);
        G_GNUC_END_IGNORE_DEPRECATIONS
        g_object_unref(display);
    }
    store_release(client->store);
    client->store = NULL;
    g_socket_close(client->connection, NULL);
    clients = g_list_remove(clients, client);
    if (!server_mode) {
        result = status;
        g_main_loop_quit(loop);
    }
    client_unref(client);
}

static void release_policy(gpointer data)
{
    struct pending_policy *pending = data;
    if (pending->timeout) g_source_remove(pending->timeout);
    webkit_policy_decision_ignore(pending->decision);
    g_object_unref(pending->decision);
    g_free(pending);
}

static gboolean policy_expired(gpointer data)
{
    struct pending_policy *pending = data;
    Client *client = client_ref(pending->client);
    pending->timeout = 0;
    g_hash_table_remove(client->policies, GUINT_TO_POINTER(pending->id));
    client_unref(client);
    return G_SOURCE_REMOVE;
}

static gboolean flush_output_inner(Client *client, GSocket *socket, GIOCondition condition, gpointer unused)
{
    if (condition & (G_IO_HUP | G_IO_ERR | G_IO_NVAL)) {
        client_close(client, 1);
        return G_SOURCE_REMOVE;
    }

    while (!g_queue_is_empty(&client->output)) {
        GBytes *frame = g_queue_peek_head(&client->output);
        gsize size;
        const char *data = g_bytes_get_data(frame, &size);
        GError *error = NULL;
        gssize sent = g_socket_send(socket, data + client->output_offset, size - client->output_offset, NULL, &error);
        if (sent < 0) {
            gboolean blocked = g_error_matches(error, G_IO_ERROR, G_IO_ERROR_WOULD_BLOCK);
            g_clear_error(&error);
            if (!blocked)
                client_close(client, 1);
            return blocked ? G_SOURCE_CONTINUE : G_SOURCE_REMOVE;
        }
        if (!sent) {
            client_close(client, 1);
            return G_SOURCE_REMOVE;
        }
        client->output_offset += sent;
        client->output_bytes -= sent;
        if (client->output_offset == size) {
            g_bytes_unref(g_queue_pop_head(&client->output));
            client->output_offset = 0;
        }
    }
    if (client->output_source) {
        g_source_destroy(client->output_source);
        g_source_unref(client->output_source);
        client->output_source = NULL;
    }
    return G_SOURCE_REMOVE;
}

static void send_frame(Client *client, guint32 opcode, guint32 id, const void *payload, gsize length)
{
    if (client->closed)
        return;
    if (length > DW_MAX_PAYLOAD || client->output_bytes + length + 12 > DW_MAX_PAYLOAD) {
        client_close(client, 1);
        return;
    }
    guint32 header[] = {GUINT32_TO_BE(length), GUINT32_TO_BE(opcode), GUINT32_TO_BE(id)};
    GByteArray *frame = g_byte_array_sized_new(length + sizeof(header));
    g_byte_array_append(frame, (guint8 *)header, sizeof(header));
    if (length)
        g_byte_array_append(frame, payload, length);
    g_queue_push_tail(&client->output, g_byte_array_free_to_bytes(frame));
    client->output_bytes += length + sizeof(header);
    flush_output_inner(client, client->connection, G_IO_OUT, NULL);
    if (!client->closed && !client->output_source && !g_queue_is_empty(&client->output)) {
        client->output_source = g_socket_create_source(client->connection, G_IO_OUT | G_IO_HUP | G_IO_ERR, NULL);
        g_source_set_callback(client->output_source, G_SOURCE_FUNC(flush_output), client, NULL);
        g_source_attach(client->output_source, NULL);
    }
}

static void send_number(Client *client, guint32 opcode, guint32 id, guint32 value)
{
    value = GUINT32_TO_BE(value);
    send_frame(client, opcode, id, &value, sizeof(value));
}

struct response_headers {
    GByteArray *payload;
    guint count;
    gboolean valid;
};

static void append_response_header(const char *name, const char *value, gpointer data)
{
    struct response_headers *headers = data;
    gsize name_length = strlen(name), value_length = strlen(value);
    if (!headers->valid || headers->count >= 1024 ||
        name_length + value_length > DW_MAX_PAYLOAD - 8 ||
        headers->payload->len > DW_MAX_PAYLOAD - 8 - name_length - value_length) {
        headers->valid = FALSE;
        return;
    }
    guint32 sizes[] = {GUINT32_TO_BE(name_length), GUINT32_TO_BE(value_length)};
    g_byte_array_append(headers->payload, (guint8 *)sizes, sizeof(sizes));
    g_byte_array_append(headers->payload, (const guint8 *)name, name_length);
    g_byte_array_append(headers->payload, (const guint8 *)value, value_length);
    ++headers->count;
}

static void send_response_policy(Client *client, WebKitResponsePolicyDecision *decision, guint32 identifier)
{
    WebKitURIResponse *response = webkit_response_policy_decision_get_response(decision);
    const char *uri = webkit_uri_response_get_uri(response);
    const char *mime = webkit_uri_response_get_mime_type(response);
    if (!mime) mime = "";
    gsize uri_length = strlen(uri), mime_length = strlen(mime);
    if (uri_length + mime_length > DW_MAX_PAYLOAD - 28) {
        client_close(client, 1);
        return;
    }
    SoupMessageHeaders *http = webkit_uri_response_get_http_headers(response);
    guint64 length = webkit_uri_response_get_content_length(response);
    if (!length && (!http || !soup_message_headers_get_one(http, "Content-Length")))
        length = G_MAXUINT64;
    guint flags = (webkit_response_policy_decision_is_main_frame_main_resource(decision) ? 1 : 0) |
        (webkit_response_policy_decision_is_mime_type_supported(decision) ? 2 : 0);
    guint32 prefix[] = {GUINT32_TO_BE(flags), GUINT32_TO_BE(webkit_uri_response_get_status_code(response)),
        GUINT32_TO_BE(length >> 32), GUINT32_TO_BE(length), GUINT32_TO_BE(uri_length),
        GUINT32_TO_BE(mime_length), 0};
    GByteArray *payload = g_byte_array_new();
    g_byte_array_append(payload, (const guint8 *)prefix, sizeof(prefix));
    g_byte_array_append(payload, (const guint8 *)uri, uri_length);
    g_byte_array_append(payload, (const guint8 *)mime, mime_length);
    struct response_headers headers = {payload, 0, TRUE};
    if (http) soup_message_headers_foreach(http, append_response_header, &headers);
    guint32 count = GUINT32_TO_BE(headers.count);
    memcpy(payload->data + 24, &count, sizeof(count));
    if (headers.valid)
        send_frame(client, DW_RESPONSE_POLICY, identifier, payload->data, payload->len);
    else
        client_close(client, 1);
    g_byte_array_unref(payload);
}

static gboolean decide_policy_inner(Client *client, WebKitWebView *webview, WebKitPolicyDecision *decision,
    WebKitPolicyDecisionType type, gpointer unused)
{
    if (client->closed || g_hash_table_size(client->policies) >= 64) {
        webkit_policy_decision_ignore(decision);
        return TRUE;
    }
    struct pending_policy *pending = g_new0(struct pending_policy, 1);
    do {
        ++client->next_policy;
    } while (!client->next_policy || g_hash_table_contains(client->policies, GUINT_TO_POINTER(client->next_policy)));
    pending->id = client->next_policy;
    pending->client = client;
    pending->decision = g_object_ref(decision);
    pending->timeout = g_timeout_add_seconds(30, policy_expired, pending);
    g_hash_table_insert(client->policies, GUINT_TO_POINTER(pending->id), pending);
    if (type == WEBKIT_POLICY_DECISION_TYPE_RESPONSE) {
        WebKitURIResponse *response = webkit_response_policy_decision_get_response(
            WEBKIT_RESPONSE_POLICY_DECISION(decision));
        const char *mime = webkit_uri_response_get_mime_type(response);
        guint category = !g_strcmp0(mime, "text/html") ? 1 :
            !g_strcmp0(mime, "application/json") ? 2 : 0;
        record_engine_status(client, 19, webkit_uri_response_get_status_code(response), category);
        send_response_policy(client, WEBKIT_RESPONSE_POLICY_DECISION(decision), pending->id);
        return TRUE;
    }
    WebKitNavigationAction *action = webkit_navigation_policy_decision_get_navigation_action(
        WEBKIT_NAVIGATION_POLICY_DECISION(decision));
    WebKitURIRequest *request = webkit_navigation_action_get_request(action);
    const char *uri = webkit_uri_request_get_uri(request);
    const char *method = webkit_uri_request_get_http_method(request);
    if (!method || !*method) method = "GET";
    gsize uri_length = strlen(uri), method_length = strlen(method);
    if (uri_length > DW_MAX_PAYLOAD - 12 || method_length > DW_MAX_PAYLOAD - 12 - uri_length) {
        client_close(client, 1);
        return TRUE;
    }
    guint32 type_value = webkit_navigation_action_get_navigation_type(action);
    type_value = GUINT32_TO_BE(type_value <= 4 ? type_value : G_MAXUINT32);
    guint32 prefix[] = {type_value, GUINT32_TO_BE(uri_length), GUINT32_TO_BE(method_length)};
    GByteArray *payload = g_byte_array_new();
    g_byte_array_append(payload, (const guint8 *)prefix, sizeof(prefix));
    g_byte_array_append(payload, (const guint8 *)uri, uri_length);
    g_byte_array_append(payload, (const guint8 *)method, method_length);
    send_frame(client, DW_POLICY, pending->id, payload->data, payload->len);
    g_byte_array_unref(payload);
    return TRUE;
}

static void load_changed_inner(Client *client, WebKitWebView *webview, WebKitLoadEvent event, gpointer unused)
{
    if (event == WEBKIT_LOAD_STARTED) {
        if (client->passkeys) oriel_passkey_portal_cancel(client->passkeys);
        client->active_navigation = client->requested_navigation;
        client->requested_navigation = 0;
    }
    record_engine_status(client, 8, 0, event);
    if (event == WEBKIT_LOAD_FINISHED)
        record_engine_status(client, 16, gtk_widget_get_width(GTK_WIDGET(webview)),
            gtk_widget_get_height(GTK_WIDGET(webview)));
    send_number(client, DW_LOAD_CHANGED, client->active_navigation, event);
    if (event == WEBKIT_LOAD_FINISHED && client->diagnostic_cancellable) {
        if (client->diagnostic_timeout)
            g_source_remove(client->diagnostic_timeout);
        client->diagnostic_timeout = g_timeout_add_full(G_PRIORITY_DEFAULT, 500, diagnostic_snapshot,
            client_ref(client), (GDestroyNotify)client_unref);
    }
}

static void record_engine_status(Client *client, guint event, guint domain, gint code)
{
    const char *path = g_getenv("DARLING_NATIVE_WEBVIEW_DIAGNOSTIC_FILE");
    gboolean render = (event >= 24 && event <= 26) || event == 29;
    guint *records = render ? &client->render_records : &client->records;
    if (!path || *records >= (render ? 24 : 64))
        return;
    int fd = open(path, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0600);
    if (fd < 0)
        return;
    struct stat info;
    if (fstat(fd, &info) == 0 && S_ISREG(info.st_mode) && info.st_uid == geteuid() && !(info.st_mode & 077)) {
        char line[128];
        int length = snprintf(line, sizeof(line), "{\"client\":%u,\"event\":%u,\"domain\":%u,\"code\":%d}\n", client->identifier, event, domain, code);
        if (length > 0 && (gsize)length < sizeof(line)) {
            ssize_t ignored = write(fd, line, length);
            (void)ignored;
            ++*records;
        }
    }
    close(fd);
}

static gboolean load_failed_tls_inner(Client *client, WebKitWebView *webview, const char *uri,
    GTlsCertificate *certificate, GTlsCertificateFlags flags, gpointer unused)
{
    record_engine_status(client, 5, 3, flags);
    return FALSE; /* Keep the engine's certificate validation and failure path. */
}

static void web_process_terminated_inner(Client *client, WebKitWebView *webview, WebKitWebProcessTerminationReason reason, gpointer unused)
{
    if (client->passkeys) oriel_passkey_portal_cancel(client->passkeys);
    record_engine_status(client, 6, 0, reason);
}

static gboolean load_failed_inner(Client *client, WebKitWebView *webview, WebKitLoadEvent event,
    const char *uri, GError *error, gpointer unused)
{
    guint kind;
    if (g_error_matches(error, WEBKIT_NETWORK_ERROR, WEBKIT_NETWORK_ERROR_CANCELLED) ||
        g_error_matches(error, WEBKIT_POLICY_ERROR, WEBKIT_POLICY_ERROR_FRAME_LOAD_INTERRUPTED_BY_POLICY_CHANGE) ||
        g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CANCELLED))
        kind = DW_ERROR_CANCELLED;
    else
        kind = error->domain == WEBKIT_NETWORK_ERROR ? DW_ERROR_NETWORK :
            error->domain == WEBKIT_POLICY_ERROR ? DW_ERROR_POLICY :
            error->domain == G_TLS_ERROR ? DW_ERROR_TLS :
            error->domain == G_IO_ERROR ? DW_ERROR_IO : DW_ERROR_OTHER;
    record_engine_status(client, event, kind, error->code);
    guint32 failure[] = {GUINT32_TO_BE(kind), GUINT32_TO_BE((guint32)error->code)};
    send_frame(client, DW_LOAD_FAILED, client->active_navigation, failure, sizeof(failure));
    /* Suppress the engine's diagnostic error page, which may reproduce a URI. */
    return TRUE;
}

static gboolean valid_text(const guint8 *data, gsize length)
{
    return !memchr(data, 0, length) && g_utf8_validate((const char *)data, length, NULL);
}

static gboolean size_valid(guint32 width, guint32 height)
{
    return width && height && width <= 16384 && height <= 16384;
}

static void anchor_surface_inner(Client *client, GdkSurface *surface, int width, int height, gpointer unused)
{
    /* GTK tracks toplevel positions in root coordinates. The foreign parent
     * owns this child's placement, so restore parent-relative origin on layout. */
    if (client->closed)
        return;
    XMoveWindow(client->embedded_display, client->embedded_child, 0, 0);
    XFlush(client->embedded_display);
}

static void uri_changed(WebKitWebView *view, GParamSpec *parameter, gpointer data)
{
    Client *client = client_ref(data);
    if (!client->closed) {
        const char *uri = webkit_web_view_get_uri(view);
        gsize length = uri ? strlen(uri) : 0;
        if (length <= DW_MAX_PAYLOAD)
            send_frame(client, DW_URI_CHANGED,
                client->requested_navigation ? client->requested_navigation : client->active_navigation,
                (const guint8 *)uri, length);
        else
            client_close(client, 1);
    }
    client_unref(client);
}

static void load_progress(WebKitWebView *view, GParamSpec *parameter, gpointer data)
{
    Client *client = client_ref(data);
    double progress = webkit_web_view_get_estimated_load_progress(view);
    if (!client->closed && isfinite(progress))
        send_number(client, DW_LOAD_PROGRESS,
            client->requested_navigation ? client->requested_navigation : client->active_navigation,
            (guint32)(CLAMP(progress, 0.0, 1.0) * 1000000));
    client_unref(client);
}

static void resource_failed(WebKitWebResource *resource, GError *error, WebKitWebView *view)
{
    Client *client = g_object_get_data(G_OBJECT(view), "oriel-client");
    if (!client || client->closed)
        return;
    client_ref(client);
    guint domain = error->domain == WEBKIT_NETWORK_ERROR ? 1 :
        error->domain == WEBKIT_POLICY_ERROR ? 2 : error->domain == G_TLS_ERROR ? 3 :
        error->domain == G_IO_ERROR ? 4 : 0;
    record_engine_status(client, 21, domain, error->code);
    client_unref(client);
}

static void resource_response(WebKitWebResource *resource, GParamSpec *parameter, WebKitWebView *view)
{
    Client *client = g_object_get_data(G_OBJECT(view), "oriel-client");
    WebKitURIResponse *response = webkit_web_resource_get_response(resource);
    if (!client || client->closed || !response)
        return;
    client_ref(client);
    const char *mime = webkit_uri_response_get_mime_type(response);
    guint category = !g_strcmp0(mime, "text/html") ? 1 :
        !g_strcmp0(mime, "application/json") ? 2 :
        (!g_strcmp0(mime, "text/javascript") || !g_strcmp0(mime, "application/javascript")) ? 3 :
        !g_strcmp0(mime, "text/css") ? 4 : 0;
    record_engine_status(client, 22, webkit_uri_response_get_status_code(response), category);
    client_unref(client);
}

static void resource_started(WebKitWebView *view, WebKitWebResource *resource,
    WebKitURIRequest *request, gpointer data)
{
    /* Weak object-bound connections cannot outlive the view. Close clears its
     * client pointer before tearing down pending resource operations. */
    g_signal_connect_object(resource, "failed", G_CALLBACK(resource_failed), view, 0);
    g_signal_connect_object(resource, "notify::response", G_CALLBACK(resource_response), view, 0);
}

static void diagnostic_snapshot_finished(GObject *object, GAsyncResult *result, gpointer data)
{
    Client *client = data;
    GError *error = NULL;
    GdkTexture *texture = webkit_web_view_get_snapshot_finish(WEBKIT_WEB_VIEW(object), result, &error);
    if (texture && !client->closed) {
        int width = gdk_texture_get_width(texture), height = gdk_texture_get_height(texture);
        if (width > 0 && height > 0 && (guint64)width * height <= 2000000) {
            gsize stride = (gsize)width * 4;
            guint8 *pixels = g_malloc_n(height, stride);
            gdk_texture_download(texture, pixels, stride);
            guint white = 0;
            for (int y = 0; y < 32; ++y) {
                for (int x = 0; x < 32; ++x) {
                    guint8 *pixel = pixels + ((2 * y + 1) * height / 64) * stride +
                        ((2 * x + 1) * width / 64) * 4;
                    guint background = 255 - pixel[3];
                    white += pixel[0] + background >= 248 && pixel[1] + background >= 248 &&
                        pixel[2] + background >= 248;
                }
            }
            record_engine_status(client, 24, white, 1024);
            g_free(pixels);
        } else
            record_engine_status(client, 26, 1, 0);
    } else if (!texture && !client->closed) {
        record_engine_status(client, 26, 0, error ? error->code : -1);
    }
    g_clear_object(&texture);
    g_clear_error(&error);
    client_unref(client);
}

static gboolean diagnostic_snapshot(gpointer data)
{
    Client *client = data;
    client->diagnostic_timeout = 0;
    if (!client->closed && client->render_records < 24)
        webkit_web_view_get_snapshot(client->view, WEBKIT_SNAPSHOT_REGION_VISIBLE,
            WEBKIT_SNAPSHOT_OPTIONS_NONE, client->diagnostic_cancellable,
            diagnostic_snapshot_finished, client_ref(client));
    return G_SOURCE_REMOVE;
}

static gboolean report_render_state(gpointer unused)
{
    GPtrArray *live = g_ptr_array_new_with_free_func((GDestroyNotify)client_unref);
    for (GList *item = clients; item; item = item->next)
        g_ptr_array_add(live, client_ref(item->data));

    for (guint i = 0; i < live->len; ++i) {
        Client *client = g_ptr_array_index(live, i);
        if (client->closed || !client->view || !client->diagnostic_cancellable || client->render_records >= 24)
            continue;
        if (client->diagnostic_timeout) {
            g_source_remove(client->diagnostic_timeout);
            client->diagnostic_timeout = 0;
        }
        webkit_web_view_evaluate_javascript(client->view,
            "dispatchEvent(new Event('orielNumericProbe'))", -1, NULL, NULL,
            client->diagnostic_cancellable, NULL, NULL);
        diagnostic_snapshot(client);
    }
    g_ptr_array_unref(live);
    return G_SOURCE_CONTINUE;
}

static gboolean redraw_clients(gpointer unused)
{
    for (GList *item = clients; item; item = item->next) {
        Client *client = item->data;
        if (!client->closed && client->view)
            gtk_widget_queue_draw(GTK_WIDGET(client->view));
    }
    return G_SOURCE_CONTINUE;
}

/* Diagnostic-only script reports categories and structural flags, never
 * exception text, URLs, field values, promise values or page text. */
static void diagnostic_script_message(WebKitUserContentManager *manager, JSCValue *value, gpointer data)
{
    Client *client = client_ref(data);
    if (!client->closed && jsc_value_is_number(value)) {
        gint event = jsc_value_to_int32(value);
        if (event >= 0 && event <= 3)
            record_engine_status(client, 18, 0, event);
        else if (event >= 1024 && event <= 2047)
            record_engine_status(client, 25, event - 1024, 0);
        else if (event >= 0x10000000 && event <= 0x1fffffff)
            record_engine_status(client, 29, (event >> 14) & 0x3fff, event & 0x3fff);
    }
    client_unref(client);
}

static void install_script_diagnostics(Client *client)
{
    if (!g_getenv("DARLING_NATIVE_WEBVIEW_DIAGNOSTIC_FILE"))
        return;
    client->diagnostic_cancellable = g_cancellable_new();
    g_object_set_data(G_OBJECT(client->view), "oriel-client", client);
    g_signal_connect(client->view, "resource-load-started", G_CALLBACK(resource_started), client);
    WebKitUserContentManager *manager = webkit_web_view_get_user_content_manager(client->view);
    g_signal_connect(manager, "script-message-received::orielNumericDiagnostic",
        G_CALLBACK(diagnostic_script_message), client);
    if (!webkit_user_content_manager_register_script_message_handler(manager, "orielNumericDiagnostic", NULL))
        return;
    WebKitUserScript *script = webkit_user_script_new(
        "(()=>{const emit=n=>window.webkit.messageHandlers.orielNumericDiagnostic.postMessage(n);"
        "const report=()=>{"
        "const b=document.body,s=b&&getComputedStyle(b);"
        "const visible=e=>{if(!e||!e.getClientRects().length)return false;"
        "for(let n=e;n;n=n.parentElement){const c=getComputedStyle(n);"
        "if(c.display==='none'||c.visibility==='hidden'||Number(c.opacity)===0)return false}return true};"
        "let f=b?1:0;if(b&&b.childElementCount)f|=2;if(s&&s.display!=='none')f|=4;"
        "if(s&&s.visibility!=='hidden'&&Number(s.opacity)>0)f|=8;"
        "const email=[...document.querySelectorAll('input[type=email],input[name=loginfmt]')].find(visible);"
        "if(email){f|=16;const r=email.getBoundingClientRect(),x=Math.round(r.left+r.width/2),y=Math.round(r.top+r.height/2);"
        "if(x>=0&&x<16384&&y>=0&&y<16384)emit(0x10000000+x*16384+y)}"
        "if([...document.querySelectorAll('input[type=password]')].some(visible))f|=32;"
        "if([...document.forms].some(visible))f|=64;if(innerWidth>0&&innerHeight>0)f|=128;"
        "if(document.visibilityState==='visible')f|=256;if(document.hasFocus())f|=512;emit(1024+f)};"
        "addEventListener('error',()=>emit(1),true);"
        "addEventListener('unhandledrejection',()=>emit(2));"
        "addEventListener('orielNumericProbe',report);"
        "addEventListener('load',()=>{emit(3);setTimeout(report,500)});emit(0)})()",
        WEBKIT_USER_CONTENT_INJECT_TOP_FRAME, WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START, NULL, NULL);
    webkit_user_content_manager_add_script(manager, script);
    webkit_user_script_unref(script);
}

static gboolean embedded_input(GtkEventControllerLegacy *controller, GdkEvent *event, gpointer data)
{
    Client *client = client_ref(data);
    GdkEventType type = gdk_event_get_event_type(event);
    if (!client->closed && client->embedded_display &&
        (type == GDK_BUTTON_PRESS || type == GDK_TOUCH_BEGIN)) {
        /* This is an embedded child, so the outer window manager cannot give
         * it keyboard focus when it activates the Cocoa toplevel. */
        gtk_widget_grab_focus(GTK_WIDGET(client->view));
        XSetInputFocus(client->embedded_display, client->embedded_child,
            RevertToParent, gdk_event_get_time(event));
        XFlush(client->embedded_display);
    }
    client_unref(client);
    return FALSE; /* Keep normal WebKit pointer/touch handling. */
}

static gboolean passkey_message(WebKitWebView *view, WebKitUserMessage *message, gpointer data)
{
    Client *client = data;
    return client->passkeys && oriel_passkey_portal_message(client->passkeys, message);
}

static void initialize_passkey_extension(void)
{
    char *executable = g_file_read_link("/proc/self/exe", NULL);
    if (!executable) return;
    char *directory = g_path_get_dirname(executable);
    char *extension = g_build_filename(directory, "web-process-extensions", NULL);
    g_free(directory);
    g_free(executable);
    if (!g_file_test(extension, G_FILE_TEST_IS_DIR)) {
        g_free(extension);
        return;
    }

    GBytes *resource = g_resources_lookup_data("/org/oriel/webview/passkey.js",
        G_RESOURCE_LOOKUP_FLAGS_NONE, NULL);
    if (resource) {
        gsize length;
        const char *data = g_bytes_get_data(resource, &length);
        char *script = g_strndup(data, length);
        WebKitWebContext *context = webkit_web_context_get_default();
        webkit_web_context_add_path_to_sandbox(context, extension, TRUE);
        webkit_web_context_set_web_process_extensions_directory(context, extension);
        webkit_web_context_set_web_process_extensions_initialization_user_data(context,
            g_variant_new_string(script));
        g_free(script);
        g_bytes_unref(resource);
    }
    g_free(extension);
}

#ifdef GDK_WINDOWING_WAYLAND
static void own_window_exported(GdkToplevel *toplevel, const char *handle, gpointer data)
{
    Client *client = data;
    if (client->closed || !gtk_widget_get_mapped(client->window))
        return;
    g_free(client->exported);
    client->exported = g_strdup(handle);
    char *parent_window = g_strdup_printf("wayland:%s", handle);
    oriel_passkey_portal_set_parent(client->passkeys, parent_window);
    g_free(parent_window);
}
#endif

/* The client closes the view; the window manager cannot. */
static gboolean refuse_close(GtkWindow *window, gpointer data)
{
    return TRUE;
}

/* The portal places its dialogs over the own window by its xdg-foreign handle, which lasts as long
 * as the window is mapped. */
static void own_window_mapped(GtkWidget *window, gpointer data)
{
#ifdef GDK_WINDOWING_WAYLAND
    Client *client = data;
    GdkSurface *surface = gtk_native_get_surface(GTK_NATIVE(window));
    if (!client->closed && GDK_IS_WAYLAND_TOPLEVEL(surface))
        gdk_wayland_toplevel_export_handle(GDK_TOPLEVEL(surface), own_window_exported,
            client_ref(client), (GDestroyNotify)client_unref);
#endif
}

static void own_window_unmapped(GtkWidget *window, gpointer data)
{
#ifdef GDK_WINDOWING_WAYLAND
    Client *client = data;
    GdkSurface *surface = gtk_native_get_surface(GTK_NATIVE(window));
    if (client->exported && GDK_IS_WAYLAND_TOPLEVEL(surface))
        gdk_wayland_toplevel_drop_exported_handle(GDK_TOPLEVEL(surface), client->exported);
    g_clear_pointer(&client->exported, g_free);
    if (!client->closed)
        oriel_passkey_portal_set_parent(client->passkeys, "");
#endif
}

/* Keeps the own window over the client's toplevel, as a sheet or dialog of it would be. Only a
 * Wayland helper can use the handle; the compositor may not support xdg-foreign. */
static void set_transient_for(Client *client, const guint8 *data, gsize length)
{
#ifdef GDK_WINDOWING_WAYLAND
    GdkSurface *surface = gtk_native_get_surface(GTK_NATIVE(client->window));
    if (length && GDK_IS_WAYLAND_TOPLEVEL(surface)) {
        char *handle = g_strndup((const char *)data, length);
        gdk_wayland_toplevel_set_transient_for_exported(GDK_TOPLEVEL(surface), handle);
        g_free(handle);
    }
#endif
}

static gboolean create_view(Client *client, const guint8 *data, gsize length)
{
    if (client->store || length != 28 || read_u32(data) != DW_VERSION ||
        !size_valid(read_u32(data + 8), read_u32(data + 12)) || read_u32(data + 16) > 1)
        return FALSE;

    guint views = 0;
    for (GList *item = clients; item; item = item->next)
        views += ((Client *)item->data)->view != NULL;
    if (views >= 16)
        return FALSE;

    client->store = store_acquire(client, read_u32(data + 16),
        ((guint64)read_u32(data + 20) << 32) | read_u32(data + 24));
    if (!client->store) return FALSE;
    record_engine_status(client, 14, read_u32(data + 8), read_u32(data + 12));
    guint32 parent = read_u32(data + 4);
    client->own_window = !parent;
    client->window = g_object_ref_sink(gtk_window_new());
    client->view = g_object_ref_sink(g_object_new(WEBKIT_TYPE_WEB_VIEW,
        "network-session", client->store->session, NULL));
    if (client->own_window) {
        /* A Wayland client cannot embed another client's surface, so the page gets a dialog-like
         * window, sized by the client, titled by the page and shown with DW_VISIBLE. */
        gtk_window_set_resizable(GTK_WINDOW(client->window), FALSE);
        gtk_window_set_deletable(GTK_WINDOW(client->window), FALSE);
        gtk_widget_set_size_request(GTK_WIDGET(client->view), read_u32(data + 8), read_u32(data + 12));
        g_object_bind_property(client->view, "title", client->window, "title", G_BINDING_SYNC_CREATE);
        g_signal_connect(client->window, "close-request", G_CALLBACK(refuse_close), NULL);
        g_signal_connect(client->window, "map", G_CALLBACK(own_window_mapped), client);
        g_signal_connect(client->window, "unmap", G_CALLBACK(own_window_unmapped), client);
        client->passkeys = oriel_passkey_portal_new(client->view, "");
    } else {
        gtk_window_set_decorated(GTK_WINDOW(client->window), FALSE);
        gtk_window_set_default_size(GTK_WINDOW(client->window), read_u32(data + 8), read_u32(data + 12));
        char *parent_window = g_strdup_printf("x11:%x", parent);
        client->passkeys = oriel_passkey_portal_new(client->view, parent_window);
        g_free(parent_window);
    }
    g_signal_connect(client->view, "user-message-received", G_CALLBACK(passkey_message), client);
    client->input_controller = gtk_event_controller_legacy_new();
    gtk_event_controller_set_propagation_phase(client->input_controller, GTK_PHASE_CAPTURE);
    g_signal_connect(client->input_controller, "event", G_CALLBACK(embedded_input), client);
    gtk_widget_add_controller(GTK_WIDGET(client->view), client->input_controller);
    install_script_diagnostics(client);
    webkit_settings_set_hardware_acceleration_policy(webkit_web_view_get_settings(client->view),
        WEBKIT_HARDWARE_ACCELERATION_POLICY_NEVER);
    g_signal_connect(client->view, "decide-policy", G_CALLBACK(decide_policy), client);
    g_signal_connect(client->view, "load-changed", G_CALLBACK(load_changed), client);
    g_signal_connect(client->view, "notify::estimated-load-progress", G_CALLBACK(load_progress), client);
    g_signal_connect(client->view, "notify::uri", G_CALLBACK(uri_changed), client);
    g_signal_connect(client->view, "load-failed", G_CALLBACK(load_failed), client);
    g_signal_connect(client->view, "load-failed-with-tls-errors", G_CALLBACK(load_failed_tls), client);
    g_signal_connect(client->view, "web-process-terminated", G_CALLBACK(web_process_terminated), client);
    gtk_window_set_child(GTK_WINDOW(client->window), GTK_WIDGET(client->view));
    gtk_widget_realize(client->window);

    GdkSurface *surface = gtk_native_get_surface(GTK_NATIVE(client->window));
    if (client->own_window) {
        if (GDK_IS_X11_SURFACE(surface)) {
            G_GNUC_BEGIN_IGNORE_DEPRECATIONS
            char *parent_window = g_strdup_printf("x11:%lx", gdk_x11_surface_get_xid(surface));
            G_GNUC_END_IGNORE_DEPRECATIONS
            oriel_passkey_portal_set_parent(client->passkeys, parent_window);
            g_free(parent_window);
        }
        record_engine_status(client, 17, 0, 0);
        send_number(client, DW_READY, 0, 0);
        return TRUE;
    }
    if (!GDK_IS_X11_SURFACE(surface))
        return FALSE;
    /* GTK 4.18 deprecated X11 embedding; keep it isolated to this backend. */
    G_GNUC_BEGIN_IGNORE_DEPRECATIONS
    Display *display = gdk_x11_display_get_xdisplay(gdk_surface_get_display(surface));
    Window child = gdk_x11_surface_get_xid(surface);
    G_GNUC_END_IGNORE_DEPRECATIONS
    /* Reparent before the first map so the WM never owns this as a root
     * toplevel. It must remain an ordinary child in the Cocoa X11 hierarchy. */
    client->embedded_display = display;
    client->embedded_child = child;
    XReparentWindow(display, child, parent, 0, 0);
    g_signal_connect_after(surface, "layout", G_CALLBACK(anchor_surface), client);
    gtk_window_present(GTK_WINDOW(client->window));
    anchor_surface_inner(client, surface, 0, 0, NULL);
    XSync(display, False);
    record_engine_status(client, 17, 0, (gint)child);
    send_number(client, DW_READY, 0, child);
    return TRUE;
}

static void record_request_scheme(Client *client, const char *uri)
{
    char *scheme = g_uri_parse_scheme(uri);
    const char *known[] = {"http", "https", "about", "file", "data"};
    guint category = 0;
    for (guint i = 0; scheme && i < G_N_ELEMENTS(known); ++i) {
        if (!g_ascii_strcasecmp(scheme, known[i])) {
            category = i + 1;
            break;
        }
    }
    record_engine_status(client, 20, 0, category);
    g_free(scheme);
}

static gboolean load_request(Client *client, const guint8 *data, gsize length, guint32 id)
{
    if (length < 8)
        return FALSE;
    guint32 uri_length = read_u32(data), count = read_u32(data + 4);
    if (!uri_length || uri_length > length - 8 || count > 1024 || !valid_text(data + 8, uri_length))
        return FALSE;
    char *uri = g_strndup((const char *)data + 8, uri_length);
    WebKitURIRequest *request = webkit_uri_request_new(uri);
    g_free(uri);
    SoupMessageHeaders *headers = webkit_uri_request_get_http_headers(request);
    gsize offset = 8 + uri_length;
    gboolean valid = TRUE;
    for (guint32 i = 0; i < count; ++i) {
        if (length - offset < 8) { valid = FALSE; break; }
        guint32 name_length = read_u32(data + offset), value_length = read_u32(data + offset + 4);
        offset += 8;
        if (!headers || !name_length || name_length > length - offset ||
            value_length > length - offset - name_length ||
            !valid_text(data + offset, name_length) ||
            !valid_text(data + offset + name_length, value_length)) { valid = FALSE; break; }
        char *name = g_strndup((const char *)data + offset, name_length);
        char *value = g_strndup((const char *)data + offset + name_length, value_length);
        for (const char *p = name; *p; ++p) {
            if (!g_ascii_isalnum(*p) && !strchr("!#$%&'*+-.^_`|~", *p))
                valid = FALSE;
        }
        if (strchr(value, '\r') || strchr(value, '\n'))
            valid = FALSE;
        if (valid)
            soup_message_headers_replace(headers, name, value);
        g_free(name);
        g_free(value);
        offset += name_length + value_length;
        if (!valid)
            break;
    }
    if (valid && offset == length) {
        record_request_scheme(client, webkit_uri_request_get_uri(request));
        record_engine_status(client, 11, 0, count);
        client->requested_navigation = id;
        webkit_web_view_load_request(client->view, request);
    } else {
        valid = FALSE;
    }
    g_object_unref(request);
    return valid;
}

static void data_cleared(GObject *manager, GAsyncResult *result, gpointer data)
{
    Client *client = data;
    GError *error = NULL;
    gboolean success = webkit_website_data_manager_clear_finish(WEBKIT_WEBSITE_DATA_MANAGER(manager), result, &error);
    client->clear_pending = FALSE;
    g_clear_object(&client->clear_cancellable);
    if (!client->closed) {
        record_engine_status(client, 28, 0, success ? 0 : 1);
        send_number(client, DW_STORE_CLEARED, client->clear_identifier, success ? 0 : 1);
    }
    g_clear_error(&error);
    client_unref(client);
}

static gboolean clear_store(Client *client, guint32 id, const guint8 *data, gsize length)
{
    if (!client->store || client->view || client->clear_pending || length != 12)
        return FALSE;
    guint32 mask = read_u32(data);
    if (mask & ~DW_DATA_ALL)
        return FALSE;
    guint64 since = ((guint64)read_u32(data + 4) << 32) | read_u32(data + 8);
    guint64 now = g_get_real_time();
    record_engine_status(client, 27, mask, since ? 1 : 0);
    if (!mask || since >= now) {
        send_number(client, DW_STORE_CLEARED, id, 0);
        return TRUE;
    }
    /* GTK cannot clear cookies over a time range. A newly created ephemeral
     * store is safe to clear in full when every record is newer than since. */
    gboolean all_dates = !since || (client->store->ephemeral && since <= client->store->created);
    if (!all_dates && (mask & DW_DATA_COOKIES)) {
        send_number(client, DW_STORE_CLEARED, id, 2);
        return TRUE;
    }
    WebKitWebsiteDataTypes types = 0;
    if (mask & DW_DATA_MEMORY_CACHE) types |= WEBKIT_WEBSITE_DATA_MEMORY_CACHE;
    if (mask & DW_DATA_DISK_CACHE) types |= WEBKIT_WEBSITE_DATA_DISK_CACHE;
    if (mask & DW_DATA_OFFLINE_CACHE) types |= WEBKIT_WEBSITE_DATA_OFFLINE_APPLICATION_CACHE;
    if (mask & DW_DATA_COOKIES) types |= WEBKIT_WEBSITE_DATA_COOKIES;
    if (mask & DW_DATA_SESSION_STORAGE) types |= WEBKIT_WEBSITE_DATA_SESSION_STORAGE;
    if (mask & DW_DATA_LOCAL_STORAGE) types |= WEBKIT_WEBSITE_DATA_LOCAL_STORAGE;
    if (mask & DW_DATA_INDEXED_DB) types |= WEBKIT_WEBSITE_DATA_INDEXEDDB_DATABASES;
    if (mask & DW_DATA_FETCH_CACHE) types |= WEBKIT_WEBSITE_DATA_DOM_CACHE;
    if (mask & DW_DATA_SERVICE_WORKERS) types |= WEBKIT_WEBSITE_DATA_SERVICE_WORKER_REGISTRATIONS;
    if (!types) {
        send_number(client, DW_STORE_CLEARED, id, 0);
        return TRUE;
    }
    client->clear_pending = TRUE;
    client->clear_identifier = id;
    client->clear_cancellable = g_cancellable_new();
    WebKitWebsiteDataManager *manager = webkit_network_session_get_website_data_manager(client->store->session);
    webkit_website_data_manager_clear(manager, types, all_dates ? 0 : now - since,
        client->clear_cancellable, data_cleared, client_ref(client));
    return TRUE;
}

static gboolean command(Client *client, guint32 opcode, guint32 id, const guint8 *data, gsize length)
{
    if (opcode == DW_CREATE)
        return create_view(client, data, length);
    if (opcode == DW_STORE_OPEN) {
        if (client->store || length != 16 || read_u32(data) != DW_VERSION)
            return FALSE;
        client->store = store_acquire(client, read_u32(data + 4),
            ((guint64)read_u32(data + 8) << 32) | read_u32(data + 12));
        return client->store != NULL;
    }
    if (opcode == DW_STORE_CLEAR)
        return clear_store(client, id, data, length);
    if (!client->view)
        return FALSE;

    switch (opcode) {
    case DW_CLIENT_EVENT:
        if (length != 4 || read_u32(data) > 255)
            return FALSE;
        record_engine_status(client, 23, 0, read_u32(data));
        return TRUE;
    case DW_APPLICATION_NAME: {
        if (length > 16384 || !valid_text(data, length) ||
            memchr(data, '\r', length) || memchr(data, '\n', length))
            return FALSE;
        char *name = g_strndup((const char *)data, length);
        WebKitSettings *settings = webkit_web_view_get_settings(client->view);
        webkit_settings_set_user_agent(settings, NULL);
        char *agent = length ? g_strconcat(webkit_settings_get_user_agent(settings), " ", name, NULL) : NULL;
        webkit_settings_set_user_agent(settings, agent);
        record_engine_status(client, 30, length != 0, 0);
        g_free(agent);
        g_free(name);
        return TRUE;
    }
    case DW_LOAD_URI: {
        if (!length || !valid_text(data, length))
            return FALSE;
        char *uri = g_strndup((const char *)data, length);
        client->requested_navigation = id;
        record_request_scheme(client, uri);
        webkit_web_view_load_uri(client->view, uri);
        g_free(uri);
        return TRUE;
    }
    case DW_LOAD_REQUEST:
        return load_request(client, data, length, id);
    case DW_LOAD_HTML: {
        if (length < 4)
            return FALSE;
        guint32 base_length = read_u32(data);
        if (base_length > length - 4 || !valid_text(data + 4, base_length) ||
            !valid_text(data + 4 + base_length, length - 4 - base_length))
            return FALSE;
        char *base = g_strndup((const char *)data + 4, base_length);
        char *html = g_strndup((const char *)data + 4 + base_length, length - 4 - base_length);
        record_engine_status(client, 10, 0, length - 4 - base_length);
        client->requested_navigation = id;
        webkit_web_view_load_html(client->view, html, base_length ? base : NULL);
        g_free(base);
        g_free(html);
        return TRUE;
    }
    case DW_DECIDE: {
        if (length != 4 || read_u32(data) > 3)
            return FALSE;
        struct pending_policy *pending = g_hash_table_lookup(client->policies, GUINT_TO_POINTER(id));
        if (!pending)
            return TRUE; /* A late callback after timeout is harmless. */
        guint32 policy = read_u32(data);
        record_engine_status(client, 7, 0, policy);
        gboolean allow = policy == 1 || policy == 3;
        /* Detach before resolving: the resulting signal can close this client. */
        g_hash_table_steal(client->policies, GUINT_TO_POINTER(id));
        if (allow)
            webkit_policy_decision_use(pending->decision);
        if (!allow)
            webkit_policy_decision_ignore(pending->decision);
        g_source_remove(pending->timeout);
        g_object_unref(pending->decision);
        g_free(pending);
        return TRUE;
    }
    case DW_RESIZE:
        if (length != 8 || !size_valid(read_u32(data), read_u32(data + 4)))
            return FALSE;
        record_engine_status(client, 15, read_u32(data), read_u32(data + 4));
        if (client->own_window)
            gtk_widget_set_size_request(GTK_WIDGET(client->view), read_u32(data), read_u32(data + 4));
        else
            gtk_window_set_default_size(GTK_WINDOW(client->window), read_u32(data), read_u32(data + 4));
        return TRUE;
    case DW_TRANSIENT_FOR:
        if (!client->own_window || length > DW_MAX_HANDLE || !valid_text(data, length))
            return FALSE;
        set_transient_for(client, data, length);
        return TRUE;
    case DW_VISIBLE:
        if (!client->own_window || length != 4 || read_u32(data) > 1)
            return FALSE;
        if (read_u32(data))
            gtk_window_present(GTK_WINDOW(client->window));
        else
            gtk_widget_set_visible(client->window, FALSE);
        return TRUE;
    case DW_CLOSE:
        if (length)
            return FALSE;
        client_close(client, 0);
        return TRUE;
    default:
        return FALSE;
    }
}

static gboolean receive_input_inner(Client *client, GSocket *socket, GIOCondition condition, gpointer unused)
{
    guint8 buffer[8192];
    GError *error = NULL;
    gssize count = g_socket_receive(socket, (char *)buffer, sizeof(buffer), NULL, &error);
    if (count < 0) {
        gboolean blocked = g_error_matches(error, G_IO_ERROR, G_IO_ERROR_WOULD_BLOCK);
        g_clear_error(&error);
        if (!blocked)
            client_close(client, 1);
        return blocked ? G_SOURCE_CONTINUE : G_SOURCE_REMOVE;
    }
    if (!count) {
        client_close(client, 0);
        return G_SOURCE_REMOVE;
    }
    g_byte_array_append(client->input, buffer, count);
    while (client->input->len >= 12) {
        guint32 length = read_u32(client->input->data);
        if (length > DW_MAX_PAYLOAD) {
            client_close(client, 1);
            return G_SOURCE_REMOVE;
        }
        if (client->input->len < length + 12)
            break;
        if (!command(client, read_u32(client->input->data + 4), read_u32(client->input->data + 8), client->input->data + 12, length)) {
            client_close(client, 1);
            return G_SOURCE_REMOVE;
        }
        g_byte_array_remove_range(client->input, 0, length + 12);
        if (client->closed)
            return G_SOURCE_REMOVE;
    }
    return G_SOURCE_CONTINUE;
}

static gboolean flush_output(GSocket *socket, GIOCondition condition, gpointer data)
{
    Client *client = client_ref(data);
    gboolean keep = client->closed ? G_SOURCE_REMOVE : flush_output_inner(client, socket, condition, NULL);
    client_unref(client);
    return keep;
}

static gboolean receive_input(GSocket *socket, GIOCondition condition, gpointer data)
{
    Client *client = client_ref(data);
    gboolean keep = client->closed ? G_SOURCE_REMOVE : receive_input_inner(client, socket, condition, NULL);
    client_unref(client);
    return keep;
}

static gboolean decide_policy(WebKitWebView *view, WebKitPolicyDecision *decision, WebKitPolicyDecisionType type, gpointer data)
{
    Client *client = client_ref(data);
    gboolean handled = client->closed ? FALSE : decide_policy_inner(client, view, decision, type, NULL);
    client_unref(client);
    return handled;
}

static void load_changed(WebKitWebView *view, WebKitLoadEvent event, gpointer data)
{
    Client *client = client_ref(data);
    if (!client->closed) load_changed_inner(client, view, event, NULL);
    client_unref(client);
}

static gboolean load_failed_tls(WebKitWebView *view, const char *uri, GTlsCertificate *certificate, GTlsCertificateFlags flags, gpointer data)
{
    Client *client = client_ref(data);
    gboolean handled = client->closed ? FALSE : load_failed_tls_inner(client, view, uri, certificate, flags, NULL);
    client_unref(client);
    return handled;
}

static void web_process_terminated(WebKitWebView *view, WebKitWebProcessTerminationReason reason, gpointer data)
{
    Client *client = client_ref(data);
    if (!client->closed) web_process_terminated_inner(client, view, reason, NULL);
    client_unref(client);
}

static gboolean load_failed(WebKitWebView *view, WebKitLoadEvent event, const char *uri, GError *error, gpointer data)
{
    Client *client = client_ref(data);
    gboolean handled = client->closed ? TRUE : load_failed_inner(client, view, event, uri, error, NULL);
    client_unref(client);
    return handled;
}

static void anchor_surface(GdkSurface *surface, int width, int height, gpointer data)
{
    Client *client = client_ref(data);
    if (!client->closed) anchor_surface_inner(client, surface, width, height, NULL);
    client_unref(client);
}

static gboolean add_client(GSocket *connection)
{
    GCredentials *credentials = g_socket_get_credentials(connection, NULL);
    if (!credentials) return FALSE;
    uid_t user = g_credentials_get_unix_user(credentials, NULL);
    pid_t peer = g_credentials_get_unix_pid(credentials, NULL);
    g_object_unref(credentials);
    if (user != geteuid() || peer <= 0 || g_list_length(clients) >= 64)
        return FALSE;
    Client *client = g_new0(Client, 1);
    client->references = 1;
    client->identifier = ++next_client;
    client->peer = peer;
    client->connection = g_object_ref(connection);
    g_socket_set_blocking(connection, FALSE);
    client->input = g_byte_array_new();
    client->policies = g_hash_table_new_full(g_direct_hash, g_direct_equal, NULL, release_policy);
    client->input_source = g_socket_create_source(connection, G_IO_IN | G_IO_HUP | G_IO_ERR, NULL);
    g_source_set_callback(client->input_source, G_SOURCE_FUNC(receive_input), client, NULL);
    clients = g_list_prepend(clients, client);
    g_source_attach(client->input_source, NULL);
    return TRUE;
}

static gboolean accept_client(GSocket *listener, GIOCondition condition, gpointer unused)
{
    GSocket *connection = g_socket_accept(listener, NULL, NULL);
    if (connection) {
        add_client(connection);
        g_object_unref(connection);
    }
    return G_SOURCE_CONTINUE;
}

static gboolean shutdown_host(gpointer unused)
{
    g_main_loop_quit(loop);
    return G_SOURCE_CONTINUE;
}

int main(int argc, char **argv)
{
    gboolean tls = g_tls_backend_supports_tls(g_tls_backend_get_default());
    if (argc == 2 && !strcmp(argv[1], "--check-runtime")) {
        printf("Native WebKit TLS available=%d\n", tls);
        return tls ? 0 : 2;
    }
    server_mode = argc == 3 && !strcmp(argv[1], "--serve");
    if (!tls || (!server_mode && argc != 1)) return 2;
    if (server_mode) {
        data_directory = argv[2];
        pid_t parent = getppid();
        if (parent == 1 || prctl(PR_SET_PDEATHSIG, SIGTERM) || getppid() != parent)
            return 2;
        fcntl(4, F_SETFD, FD_CLOEXEC); /* Profile lock must not enter web children. */
    }
    signal(SIGPIPE, SIG_IGN);
    GSocket *socket = g_socket_new_from_fd(3, NULL);
    if (!socket || g_socket_get_family(socket) != G_SOCKET_FAMILY_UNIX) return 2;
    g_socket_set_blocking(socket, FALSE);
    /* the Wayland app ID and X11 class of own windows, for window manager rules. */
    g_set_prgname("oriel-webview");
    gtk_init();
    initialize_passkey_extension();
    loop = g_main_loop_new(NULL, FALSE);
    stores = g_hash_table_new_full(g_str_hash, g_str_equal, g_free, store_free);
    GSource *listener_source = NULL;
    if (server_mode) {
        listener_source = g_socket_create_source(socket, G_IO_IN, NULL);
        g_source_set_callback(listener_source, G_SOURCE_FUNC(accept_client), NULL, NULL);
        g_source_attach(listener_source, NULL);
    } else if (!add_client(socket)) {
        return 2;
    }
    guint terminate = g_unix_signal_add(SIGTERM, shutdown_host, NULL);
    guint interrupt = g_unix_signal_add(SIGINT, shutdown_host, NULL);
    guint inspect = g_getenv("DARLING_NATIVE_WEBVIEW_DIAGNOSTIC_FILE") ?
        g_unix_signal_add(SIGUSR2, report_render_state, NULL) : 0;
    guint redraw = g_getenv("DARLING_NATIVE_WEBVIEW_DIAGNOSTIC_FILE") ?
        g_unix_signal_add(SIGWINCH, redraw_clients, NULL) : 0;
    if (server_mode) {
        puts("NATIVE_WEBVIEW_ENGINE_READY");
        fflush(stdout);
        int sink = open("/dev/null", O_WRONLY | O_CLOEXEC);
        if (sink >= 0) { dup2(sink, STDOUT_FILENO); close(sink); }
    }
    g_main_loop_run(loop);
    if (listener_source) { g_source_destroy(listener_source); g_source_unref(listener_source); }
    while (clients) client_close(clients->data, 0);
    g_source_remove(terminate); g_source_remove(interrupt);
    if (inspect) g_source_remove(inspect);
    if (redraw) g_source_remove(redraw);
    g_hash_table_destroy(stores);
    g_object_unref(socket);
    g_main_loop_unref(loop);
    return result;
}
