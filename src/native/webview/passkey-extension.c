/* Native frame identity for the optional WebAuthn credential-portal bridge. */
#include <webkit/webkit-web-process-extension.h>
#include <jsc/jsc.h>
#include <string.h>

#define REQUEST_LIMIT (64 * 1024)
#define RESPONSE_LIMIT (1024 * 1024)
#define JS_SAFE_INTEGER 9007199254740991ULL

static char *bridge_source;
static guint64 next_request;
static guint64 next_document;
static GQuark document_key;
static GHashTable *pending_requests;

typedef struct {
    GWeakRef page, frame;
    guint64 document;
    char *origin;
} Binding;

typedef struct {
    Binding *binding;
    JSCContext *context;
    JSCValue *resolve;
    guint64 id;
    gboolean capability, cancelled;
} Pending;

static char *frame_origin(WebKitFrame *frame)
{
    const char *value = webkit_frame_get_uri(frame);
    GUri *uri = value ? g_uri_parse(value, G_URI_FLAGS_NONE, NULL) : NULL;
    if (!uri)
        return NULL;
    const char *scheme = g_uri_get_scheme(uri), *host = g_uri_get_host(uri);
    char *result = NULL;
    if (scheme && !g_ascii_strcasecmp(scheme, "https") && host && *host &&
        !g_uri_get_userinfo(uri)) {
        char *lower = g_ascii_strdown(host, -1);
        int port = g_uri_get_port(uri);
        result = g_uri_join(G_URI_FLAGS_NONE, "https", NULL, lower,
            port == 443 ? -1 : port, "", NULL, NULL);
        g_free(lower);
    }
    g_uri_unref(uri);
    return result;
}

static void binding_free(gpointer data)
{
    Binding *binding = data;
    g_weak_ref_clear(&binding->page);
    g_weak_ref_clear(&binding->frame);
    g_free(binding->origin);
    g_free(binding);
}

static gboolean binding_current(Binding *binding, gboolean invoking)
{
    WebKitWebPage *page = g_weak_ref_get(&binding->page);
    WebKitFrame *frame = g_weak_ref_get(&binding->frame);
    JSCContext *current = invoking && frame ? webkit_frame_get_js_context(frame) : NULL;
    const guint64 *document = frame ? g_object_get_qdata(G_OBJECT(frame), document_key) : NULL;
    char *origin = frame ? frame_origin(frame) : NULL;
    gboolean valid = page && frame && document && *document == binding->document &&
        (!invoking || (current && jsc_context_get_current() == current)) &&
        webkit_frame_is_main_frame(frame) &&
        webkit_web_page_get_main_frame(page) == frame &&
        origin && !strcmp(origin, binding->origin);
    g_free(origin);
    g_clear_object(&current);
    g_clear_object(&frame);
    g_clear_object(&page);
    return valid;
}

static void promise_executor(JSCValue *resolve, JSCValue *reject, gpointer data)
{
    Pending *pending = data;
    pending->resolve = g_object_ref(resolve);
}

static gboolean pending_page(Pending *pending, WebKitWebPage *page)
{
    WebKitWebPage *owner = g_weak_ref_get(&pending->binding->page);
    gboolean matches = owner == page;
    g_clear_object(&owner);
    return matches;
}

static gboolean verify_request(WebKitWebPage *page, WebKitUserMessage *message, gpointer data)
{
    if (strcmp(webkit_user_message_get_name(message), "oriel.webauthn.verify"))
        return FALSE;

    GVariant *parameters = webkit_user_message_get_parameters(message);
    gboolean verified = FALSE;
    if (parameters && g_variant_is_of_type(parameters, G_VARIANT_TYPE("(t)"))) {
        guint64 id;
        g_variant_get(parameters, "(t)", &id);
        Pending *pending = g_hash_table_lookup(pending_requests, &id);
        verified = pending && !pending->cancelled && pending_page(pending, page) &&
            binding_current(pending->binding, FALSE);
    }
    webkit_user_message_send_reply(message, webkit_user_message_new(
        "oriel.webauthn.verified", g_variant_new("(b)", verified)));
    return TRUE;
}

static void page_created(WebKitWebProcessExtension *extension, WebKitWebPage *page, gpointer data)
{
    g_signal_connect(page, "user-message-received", G_CALLBACK(verify_request), NULL);
}

static gboolean pending_available(WebKitWebPage *page, gboolean capability)
{
    if (g_hash_table_size(pending_requests) >= 32)
        return FALSE;

    GHashTableIter iter;
    gpointer value;
    g_hash_table_iter_init(&iter, pending_requests);
    while (g_hash_table_iter_next(&iter, NULL, &value)) {
        Pending *pending = value;
        if (pending->capability == capability && pending_page(pending, page))
            return FALSE;
    }
    return TRUE;
}

static void replied(GObject *source, GAsyncResult *result, gpointer data)
{
    Pending *pending = data;
    g_hash_table_remove(pending_requests, &pending->id);
    GError *error = NULL;
    WebKitUserMessage *reply = webkit_web_page_send_message_to_view_finish(
        WEBKIT_WEB_PAGE(source), result, &error);
    gboolean success = FALSE;
    const char *name = "NotSupportedError", *json = "";
    GVariant *parameters = reply ? webkit_user_message_get_parameters(reply) : NULL;
    if (pending->cancelled || !binding_current(pending->binding, FALSE)) {
        name = "AbortError";
    } else if (reply && !strcmp(webkit_user_message_get_name(reply), "oriel.webauthn.reply") &&
        parameters && g_variant_is_of_type(parameters, G_VARIANT_TYPE("(bss)"))) {
        g_variant_get(parameters, "(b&s&s)", &success, &name, &json);
        if (strlen(name) > 64 || strlen(json) > RESPONSE_LIMIT) {
            success = FALSE;
            name = "OperationError";
            json = "";
        }
    }

    JSCValue *envelope = jsc_value_new_object(pending->context, NULL, NULL);
    JSCValue *ok = jsc_value_new_boolean(pending->context, success);
    JSCValue *error_name = jsc_value_new_string(pending->context, name);
    JSCValue *payload = jsc_value_new_string(pending->context, json);
    jsc_value_object_set_property(envelope, "ok", ok);
    jsc_value_object_set_property(envelope, "error", error_name);
    jsc_value_object_set_property(envelope, "json", payload);
    JSCValue *ignored = jsc_value_function_callv(pending->resolve, 1, &envelope);
    g_clear_object(&ignored);
    g_object_unref(payload);
    g_object_unref(error_name);
    g_object_unref(ok);
    g_object_unref(envelope);
    g_clear_error(&error);
    g_clear_object(&reply);
    g_object_unref(pending->resolve);
    g_object_unref(pending->context);
    binding_free(pending->binding);
    g_free(pending);
}

static Binding *binding_copy(Binding *source)
{
    Binding *copy = g_new0(Binding, 1);
    GObject *page = g_weak_ref_get(&source->page);
    GObject *frame = g_weak_ref_get(&source->frame);
    g_weak_ref_init(&copy->page, page);
    g_weak_ref_init(&copy->frame, frame);
    copy->document = source->document;
    copy->origin = g_strdup(source->origin);
    g_clear_object(&page);
    g_clear_object(&frame);
    return copy;
}

static JSCValue *request(GPtrArray *arguments, gpointer data)
{
    Binding *binding = data;
    JSCContext *context = jsc_context_get_current();
    if (!binding_current(binding, TRUE)) {
        jsc_context_throw_with_name(context, "SecurityError", "Inactive credential document");
        return jsc_value_new_undefined(context);
    }
    if ((arguments->len != 2 && arguments->len != 3) ||
        !jsc_value_is_string(arguments->pdata[0]) ||
        !jsc_value_is_string(arguments->pdata[1])) {
        jsc_context_throw_with_name(context, "TypeError", "Invalid credential request");
        return jsc_value_new_undefined(context);
    }
    char *operation = jsc_value_to_string(arguments->pdata[0]);
    char *json = jsc_value_to_string(arguments->pdata[1]);
    gboolean cancel = !strcmp(operation, "cancel");
    gboolean capability = !strcmp(operation, "capabilities");
    gboolean valid = strlen(json) <= REQUEST_LIMIT &&
        (cancel || !strcmp(operation, "get") || !strcmp(operation, "create") ||
         !strcmp(operation, "capabilities"));
    guint64 id = 0;
    if (cancel && arguments->len == 3 && jsc_value_is_number(arguments->pdata[2])) {
        double number = jsc_value_to_double(arguments->pdata[2]);
        if (number >= 1 && number <= JS_SAFE_INTEGER && number == (guint64)number)
            id = (guint64)number;
    } else if (!cancel && arguments->len == 2 && next_request < JS_SAFE_INTEGER) {
        id = ++next_request;
    }
    if (!valid || !id) {
        g_free(operation);
        g_free(json);
        jsc_context_throw_with_name(context, "TypeError", "Invalid credential request");
        return jsc_value_new_undefined(context);
    }

    WebKitWebPage *page = g_weak_ref_get(&binding->page);
    if (cancel) {
        Pending *pending = g_hash_table_lookup(pending_requests, &id);
        if (!pending || pending->binding->document != binding->document ||
            !pending_page(pending, page)) {
            g_free(operation);
            g_free(json);
            g_object_unref(page);
            return jsc_value_new_undefined(context);
        }
        pending->cancelled = TRUE;
    } else if (!pending_available(page, capability)) {
        g_free(operation);
        g_free(json);
        g_object_unref(page);
        jsc_context_throw_with_name(context, "NotAllowedError", "Credential request already pending");
        return jsc_value_new_undefined(context);
    }
    WebKitUserMessage *message = webkit_user_message_new("oriel.webauthn",
        g_variant_new("(tsss)", id, binding->origin, operation, json));
    g_free(operation);
    g_free(json);
    if (cancel) {
        webkit_web_page_send_message_to_view(page, message, NULL, NULL, NULL);
        g_object_unref(page);
        return jsc_value_new_undefined(context);
    }

    Pending *pending = g_new0(Pending, 1);
    pending->binding = binding_copy(binding);
    pending->context = g_object_ref(context);
    pending->id = id;
    pending->capability = capability;
    g_hash_table_insert(pending_requests, &pending->id, pending);
    JSCValue *promise = jsc_value_new_promise(context, promise_executor, pending);
    JSCValue *value = jsc_value_new_object(context, NULL, NULL);
    JSCValue *number = jsc_value_new_number(context, id);
    jsc_value_object_set_property(value, "id", number);
    jsc_value_object_set_property(value, "promise", promise);
    g_object_unref(number);
    g_object_unref(promise);
    webkit_web_page_send_message_to_view(page, message, NULL, replied, pending);
    g_object_unref(page);
    return value;
}

static void window_cleared(WebKitScriptWorld *world, WebKitWebPage *page,
    WebKitFrame *frame, gpointer data)
{
    if (!webkit_frame_is_main_frame(frame))
        return;
    if (next_document == G_MAXUINT64)
        return;
    guint64 *document = g_new(guint64, 1);
    *document = ++next_document;
    g_object_set_qdata_full(G_OBJECT(frame), document_key, document, g_free);
    char *origin = frame_origin(frame);
    if (!origin)
        return;
    JSCContext *context = webkit_frame_get_js_context(frame);
    // This signal runs before page scripts. Capture the engine's origin and
    // secure-context state here; an HTTPS document URI can still be opaque.
    JSCValue *engine_origin = jsc_context_get_value(context, "origin");
    JSCValue *secure_context = jsc_context_get_value(context, "isSecureContext");
    char *serialized_origin = engine_origin && jsc_value_is_string(engine_origin)
        ? jsc_value_to_string(engine_origin) : NULL;
    gboolean secure = secure_context && jsc_value_is_boolean(secure_context) &&
        jsc_value_to_boolean(secure_context) && serialized_origin &&
        !strcmp(serialized_origin, origin) && !jsc_context_get_exception(context);
    g_free(serialized_origin);
    g_clear_object(&engine_origin);
    g_clear_object(&secure_context);
    if (!secure) {
        jsc_context_clear_exception(context);
        g_object_unref(context);
        g_free(origin);
        return;
    }
    Binding *binding = g_new0(Binding, 1);
    g_weak_ref_init(&binding->page, page);
    g_weak_ref_init(&binding->frame, frame);
    binding->document = *document;
    binding->origin = origin;
    JSCValue *function = jsc_value_new_function_variadic(context, "orielWebAuthn",
        G_CALLBACK(request), binding, binding_free, JSC_TYPE_VALUE);
    JSCValue *installer = jsc_context_evaluate(context, bridge_source, -1);
    if (installer && jsc_value_is_function(installer)) {
        JSCValue *ignored = jsc_value_function_callv(installer, 1, &function);
        g_clear_object(&ignored);
    }
    jsc_context_clear_exception(context);
    g_clear_object(&installer);
    g_object_unref(function);
    g_object_unref(context);
}

G_MODULE_EXPORT void webkit_web_process_extension_initialize_with_user_data(
    WebKitWebProcessExtension *extension, const GVariant *user_data)
{
    if (!user_data || !g_variant_is_of_type(user_data, G_VARIANT_TYPE_STRING))
        return;
    gsize length = 0;
    const char *source = g_variant_get_string(user_data, &length);
    if (!length || length > REQUEST_LIMIT)
        return;
    bridge_source = g_strndup(source, length);
    document_key = g_quark_from_static_string("oriel-webauthn-document");
    pending_requests = g_hash_table_new(g_int64_hash, g_int64_equal);
    g_signal_connect(extension, "page-created", G_CALLBACK(page_created), NULL);
    g_signal_connect(webkit_script_world_get_default(), "window-object-cleared",
        G_CALLBACK(window_cleared), NULL);
}
