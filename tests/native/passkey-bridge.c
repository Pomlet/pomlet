/* Owned portal/renderer integration fixture. No real credentials or network. */
#include <webkit/webkit.h>
#include <gtk/gtk.h>
#include <stdio.h>
#include <string.h>
#include <json-glib/json-glib.h>
#include "passkey-portal.h"

static GDBusConnection *bus;
static WebKitWebView *view;
static PomletPasskeyPortal *portal;
static GMainLoop *loop;
static const char *expected;
static gboolean passed;
static guint requests, closes, messages;
static gboolean hold, malformed, navigate_when_requested;
static gboolean delay_request;
static WebKitUserMessage *delayed;

static gboolean stale_complete(gpointer data)
{
    webkit_web_view_evaluate_javascript(view, "document.title='PASS:stale'", -1,
        NULL, NULL, NULL, NULL, NULL);
    return G_SOURCE_REMOVE;
}

static gboolean navigate_stale(gpointer data)
{
    webkit_web_view_load_html(view, "<!doctype html><title>stale-ready</title>",
        "https://login.pomlet.test/");
    return G_SOURCE_REMOVE;
}

static gboolean navigate(gpointer data)
{
    webkit_web_view_load_html(view, "<!doctype html><title>PASS:navigation</title>",
        "https://login.pomlet.test/");
    return G_SOURCE_REMOVE;
}

static const char interface_xml[] =
    "<node><interface name='org.freedesktop.portal.experimental.Credential'>"
    "<method name='GetCredential'><arg type='s' direction='in'/><arg type='s' direction='in'/>"
    "<arg type='a{sv}' direction='in'/><arg type='o' direction='out'/></method>"
    "<method name='CreateCredential'><arg type='s' direction='in'/><arg type='s' direction='in'/>"
    "<arg type='s' direction='in'/><arg type='a{sv}' direction='in'/><arg type='o' direction='out'/></method>"
    "<property name='HybridTransport' type='b' access='read'/>"
    "<property name='PasskeyPlatformAuthenticator' type='b' access='read'/>"
    "<property name='UserVerifyingPlatformAuthenticator' type='b' access='read'/>"
    "<property name='ConditionalGet' type='b' access='read'/>"
    "<property name='ConditionalCreate' type='b' access='read'/>"
    "<property name='version' type='u' access='read'/>"
    "</interface></node>";
static const char request_xml[] =
    "<node><interface name='org.freedesktop.portal.Request'><method name='Close'/>"
    "<signal name='Response'><arg type='u'/><arg type='a{sv}'/></signal></interface></node>";

static void close_request(GDBusConnection *connection, const char *sender,
    const char *path, const char *interface, const char *method, GVariant *parameters,
    GDBusMethodInvocation *invocation, gpointer data)
{
    closes++;
    g_dbus_method_invocation_return_value(invocation, NULL);
}

static void request_credential(GDBusConnection *connection, const char *sender,
    const char *path, const char *interface, const char *method, GVariant *parameters,
    GDBusMethodInvocation *invocation, gpointer data)
{
    requests++;
    gboolean create = !g_strcmp0(method, "CreateCredential");
    GVariant *options = g_variant_get_child_value(parameters, create ? 3 : 2);
    GVariant *origin = g_variant_get_child_value(parameters, 1);
    g_assert_cmpstr(g_variant_get_string(origin, NULL), ==, "https://login.pomlet.test");
    g_variant_unref(origin);
    const char *token = NULL;
    g_assert_true(g_variant_lookup(options, "handle_token", "&s", &token));
    const char *request_json = NULL;
    GVariant *public_key = NULL;
    if (create)
        g_assert_true(g_variant_lookup(options, "public_key", "&s", &request_json));
    else {
        public_key = g_variant_lookup_value(options, "public_key", G_VARIANT_TYPE_VARDICT);
        g_assert_nonnull(public_key);
        g_assert_true(g_variant_lookup(public_key, "request_json", "&s", &request_json));
    }
    JsonParser *parser = json_parser_new();
    g_assert_true(json_parser_load_from_data(parser, request_json, -1, NULL));
    JsonObject *request = json_node_get_object(json_parser_get_root(parser));
    g_assert_nonnull(request);
    const char *challenge = json_object_get_string_member(request, "challenge");
    g_assert_true(!g_strcmp0(challenge, "AQID") || (!create && !g_strcmp0(challenge, "AQ")));
    if (create) {
        g_assert_cmpstr(json_object_get_string_member(json_object_get_object_member(request, "rp"), "id"), ==, "pomlet.test");
        g_assert_cmpstr(json_object_get_string_member(json_object_get_object_member(request, "user"), "id"), ==, "Bw");
    } else
        g_assert_cmpstr(json_object_get_string_member(request, "rpId"), ==, "pomlet.test");
    g_object_unref(parser);
    g_clear_pointer(&public_key, g_variant_unref);
    char *name = g_strdup(sender + 1);
    for (char *p = name; *p; ++p) if (*p == '.') *p = '_';
    char *handle = g_strdup_printf("/org/freedesktop/portal/desktop/request/%s/%s", name, token);
    GDBusNodeInfo *info = g_dbus_node_info_new_for_xml(request_xml, NULL);
    static const GDBusInterfaceVTable vtable = {.method_call = close_request};
    g_assert_cmpuint(g_dbus_connection_register_object(bus, handle, info->interfaces[0],
        &vtable, NULL, NULL, NULL), >, 0);
    g_dbus_node_info_unref(info);
    g_dbus_method_invocation_return_value(invocation, g_variant_new("(o)", handle));
    if (navigate_when_requested) g_idle_add(navigate, NULL);
    if (!hold) {
        GVariantBuilder result;
        g_variant_builder_init(&result, G_VARIANT_TYPE_VARDICT);
        g_variant_builder_add(&result, "{sv}", "type", g_variant_new_string("publicKey"));
        const char *json = malformed ? "not-json" : create
            ? "{\"type\":\"public-key\",\"id\":\"Zml4dHVyZQ\",\"rawId\":\"Zml4dHVyZQ\",\"response\":{\"clientDataJSON\":\"e30\",\"attestationObject\":\"AQID\"},\"clientExtensionResults\":{}}"
            : "{\"type\":\"public-key\",\"id\":\"Zml4dHVyZQ\",\"rawId\":\"Zml4dHVyZQ\",\"response\":{\"clientDataJSON\":\"e30\",\"authenticatorData\":\"AQID\",\"signature\":\"BAUG\",\"userHandle\":null},\"clientExtensionResults\":{}}";
        g_variant_builder_add(&result, "{sv}", create ? "registration_response_json" :
            "authentication_response_json", g_variant_new_string(json));
        /* Emitting before the method reply is delivered tests subscription ordering. */
        g_dbus_connection_emit_signal(bus, sender, handle, "org.freedesktop.portal.Request",
            "Response", g_variant_new("(u@a{sv})", 0, g_variant_builder_end(&result)), NULL);
    }
    g_variant_unref(options);
    g_free(name);
    g_free(handle);
}

static GVariant *property(GDBusConnection *connection, const char *sender,
    const char *path, const char *interface, const char *name, GError **error, gpointer data)
{
    if (!strcmp(name, "version")) return g_variant_new_uint32(1);
    return g_variant_new_boolean(TRUE);
}

static gboolean message(WebKitWebView *webview, WebKitUserMessage *msg, gpointer data)
{
    messages++;
    if (delay_request && !strcmp(webkit_user_message_get_name(msg), "pomlet.webauthn")) {
        delay_request = FALSE;
        delayed = g_object_ref(msg);
        g_idle_add(navigate_stale, NULL);
        return TRUE;
    }
    return pomlet_passkey_portal_message(portal, msg);
}

static void load_changed(WebKitWebView *webview, WebKitLoadEvent event, gpointer data)
{
    if (event == WEBKIT_LOAD_STARTED) pomlet_passkey_portal_cancel(portal);
}

static void title_changed(WebKitWebView *webview, GParamSpec *spec, gpointer data)
{
    const char *title = webkit_web_view_get_title(webview);
    if (title && !strcmp(title, "stale-ready") && delayed) {
        pomlet_passkey_portal_message(portal, delayed);
        g_clear_object(&delayed);
        /* Use the UI loop: hidden renderer documents throttle DOM timers. */
        g_timeout_add(500, stale_complete, NULL);
    }
    if (title && (!strncmp(title, "PASS", 4) || !strncmp(title, "ERROR", 5))) {
        passed = !strcmp(title, expected);
        if (!passed) fprintf(stderr, "PASSKEY fixture unexpected result: %s (messages=%u, requests=%u)\n",
            title, messages, requests);
        g_main_loop_quit(loop);
    }
}

static gboolean timed_out(gpointer data)
{
    g_main_loop_quit(loop);
    return G_SOURCE_CONTINUE;
}

static void run_case(const char *name, const char *script, const char *result)
{
    expected = result;
    passed = FALSE;
    char *html = g_strdup_printf("<!doctype html><title>running</title><script>"
        "addEventListener('load',async()=>{try{%s}catch(e){document.title='ERROR:'+e.name}})"
        "</script>", script);
    webkit_web_view_load_html(view, html, "https://login.pomlet.test/");
    g_free(html);
    guint timeout = g_timeout_add_seconds(12, timed_out, NULL);
    g_main_loop_run(loop);
    g_source_remove(timeout);
    if (!passed) fprintf(stderr, "PASSKEY fixture failed case: %s title=%s delayed=%d messages=%u requests=%u\n",
        name, webkit_web_view_get_title(view), delayed != NULL, messages, requests);
    g_assert_true(passed);
    printf("PASSKEY BRIDGE PASS %s\n", name);
}

int main(int argc, char **argv)
{
    gtk_init();
    g_assert_cmpint(argc, ==, 2);
    bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, NULL);
    g_assert_nonnull(bus);
    GVariant *owned = g_dbus_connection_call_sync(bus, "org.freedesktop.DBus",
        "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName",
        g_variant_new("(su)", "org.freedesktop.portal.Desktop", 0), G_VARIANT_TYPE("(u)"),
        G_DBUS_CALL_FLAGS_NONE, 5000, NULL, NULL);
    g_assert_nonnull(owned);
    g_variant_unref(owned);
    GDBusNodeInfo *info = g_dbus_node_info_new_for_xml(interface_xml, NULL);
    GDBusInterfaceVTable vtable = {.method_call = request_credential, .get_property = property};
    guint registration = g_dbus_connection_register_object(bus, "/org/freedesktop/portal/desktop",
        info->interfaces[0], &vtable, NULL, NULL, NULL);
    g_assert_cmpuint(registration, >, 0);
    g_dbus_node_info_unref(info);

    GBytes *resource = g_resources_lookup_data("/org/pomlet/webview/passkey.js", 0, NULL);
    g_assert_nonnull(resource);
    gsize length;
    const char *data = g_bytes_get_data(resource, &length);
    char *script = g_strndup(data, length);
    WebKitWebContext *context = webkit_web_context_get_default();
    webkit_web_context_add_path_to_sandbox(context, argv[1], TRUE);
    webkit_web_context_set_web_process_extensions_directory(context, argv[1]);
    webkit_web_context_set_web_process_extensions_initialization_user_data(context, g_variant_new_string(script));
    g_free(script);
    g_bytes_unref(resource);
    view = WEBKIT_WEB_VIEW(g_object_ref_sink(webkit_web_view_new()));
    webkit_settings_set_hardware_acceleration_policy(webkit_web_view_get_settings(view), WEBKIT_HARDWARE_ACCELERATION_POLICY_NEVER);
    portal = pomlet_passkey_portal_new(view, "x11:1");
    g_signal_connect(view, "user-message-received", G_CALLBACK(message), NULL);
    g_signal_connect(view, "load-changed", G_CALLBACK(load_changed), NULL);
    g_signal_connect(view, "notify::title", G_CALLBACK(title_changed), NULL);
    loop = g_main_loop_new(NULL, FALSE);

    run_case("get", "const c=await navigator.credentials.get({publicKey:{challenge:new Uint8Array([1,2,3]),rpId:'pomlet.test'}});"
        "document.title=c instanceof PublicKeyCredential&&c.rawId.byteLength===7&&c.response.signature.byteLength===3?'PASS:get':'ERROR:shape'", "PASS:get");
    run_case("create", "const c=await navigator.credentials.create({publicKey:{challenge:new Uint8Array([1,2,3]),rp:{id:'pomlet.test',name:'Fixture'},user:{id:new Uint8Array([7]),name:'fixture',displayName:'Fixture'},pubKeyCredParams:[{type:'public-key',alg:-7}]}});"
        "document.title=c.rawId.byteLength===7&&c.response.attestationObject.byteLength===3?'PASS:create':'ERROR:shape'", "PASS:create");
    guint count = requests;
    run_case("RP rejection", "await navigator.credentials.get({publicKey:{challenge:new Uint8Array([1]),rpId:'unrelated.test'}});document.title='ERROR:accepted'", "ERROR:SecurityError");
    g_assert_cmpuint(requests, ==, count);
    run_case("public suffix rejection", "await navigator.credentials.get({publicKey:{challenge:new Uint8Array([1]),rpId:'test'}});document.title='ERROR:accepted'", "ERROR:SecurityError");
    g_assert_cmpuint(requests, ==, count);
    run_case("capabilities", "const c=await PublicKeyCredential.getClientCapabilities();document.title=c.hybridTransport&&!c.conditionalGet?'PASS:capabilities':'ERROR:capabilities'", "PASS:capabilities");
    count = requests;
    run_case("opaque iframe isolation", "const f=document.createElement('iframe');f.sandbox='allow-scripts';"
        "const p=new Promise((resolve,reject)=>addEventListener('message',e=>{if(e.source===f.contentWindow){e.data==='undefined'?resolve():reject(new Error('frame'))}}));"
        "f.srcdoc='<script>parent.postMessage(typeof PublicKeyCredential,\"*\")<\\/script>';document.body.append(f);await p;document.title='PASS:iframe'", "PASS:iframe");
    g_assert_cmpuint(requests, ==, count);
    hold = TRUE;
    run_case("abort", "const a=new AbortController();const p=navigator.credentials.get({publicKey:{challenge:new Uint8Array([1]),rpId:'pomlet.test'},signal:a.signal});setTimeout(()=>a.abort(),300);await p;document.title='ERROR:accepted'", "ERROR:AbortError");
    hold = FALSE;
    malformed = TRUE;
    run_case("malformed response", "await navigator.credentials.get({publicKey:{challenge:new Uint8Array([1]),rpId:'pomlet.test'}});document.title='ERROR:accepted'", "ERROR:DataError");
    malformed = FALSE;
    hold = TRUE;
    navigate_when_requested = TRUE;
    run_case("navigation cancels", "await navigator.credentials.get({publicKey:{challenge:new Uint8Array([1]),rpId:'pomlet.test'}})", "PASS:navigation");
    navigate_when_requested = FALSE;
    hold = FALSE;
    count = requests;
    delay_request = TRUE;
    run_case("queued old document rejected", "await navigator.credentials.get({publicKey:{challenge:new Uint8Array([1]),rpId:'pomlet.test'}})", "PASS:stale");
    g_assert_cmpuint(requests, ==, count);
    g_dbus_connection_unregister_object(bus, registration);
    run_case("missing provider capabilities", "const c=await PublicKeyCredential.getClientCapabilities();document.title=!c.hybridTransport&&!c.userVerifyingPlatformAuthenticator?'PASS:unavailable':'ERROR:capabilities'", "PASS:unavailable");
    run_case("missing provider rejects", "await navigator.credentials.get({publicKey:{challenge:new Uint8Array([1]),rpId:'pomlet.test'}});document.title='ERROR:accepted'", "ERROR:NotSupportedError");
    g_assert_cmpuint(closes, >, 0);

    pomlet_passkey_portal_free(portal);
    g_object_unref(view);
    g_main_loop_unref(loop);
    g_object_unref(bus);
    puts("PASSKEY BRIDGE COMPLETE (manufactured portal responses; no real authentication)");
    return 0;
}
