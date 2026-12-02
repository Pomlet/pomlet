/* Synthetic D-Bus peer for the broker integration test. */
#include <gio/gio.h>
#include <stdio.h>
#include <string.h>

static GDBusConnection *bus;
static guint opened, closed;

static void request_close(GDBusConnection *connection, const char *sender, const char *path,
    const char *interface, const char *method, GVariant *parameters,
    GDBusMethodInvocation *invocation, gpointer data)
{
    closed++;
    g_dbus_method_invocation_return_value(invocation, NULL);
}

static void portal_open(GDBusConnection *connection, const char *sender, const char *path,
    const char *interface, const char *method, GVariant *parameters,
    GDBusMethodInvocation *invocation, gpointer data)
{
    const char *anchor, *url, *token;
    GVariant *options;
    g_variant_get(parameters, "(&s&s@a{sv})", &anchor, &url, &options);
    g_assert_true(g_str_has_prefix(url, "https://example.test/"));
    g_assert_true(g_variant_lookup(options, "handle_token", "&s", &token));
    opened++;
    if (g_str_has_suffix(url, "/fail")) {
        g_dbus_method_invocation_return_dbus_error(invocation, "org.pomlet.Test.Failed", "Synthetic failure");
        g_variant_unref(options);
        return;
    }
    char *name = g_strdup(sender + 1);
    for (char *p = name; *p; p++) if (*p == '.') *p = '_';
    char *handle = g_strdup_printf("/org/freedesktop/portal/desktop/request/%s/%s", name, token);
    GDBusNodeInfo *info = g_dbus_node_info_new_for_xml("<node><interface name='org.freedesktop.portal.Request'>"
        "<method name='Close'/></interface></node>", NULL);
    static const GDBusInterfaceVTable vtable = {.method_call = request_close};
    g_assert_cmpuint(g_dbus_connection_register_object(bus, handle, info->interfaces[0], &vtable, NULL, NULL, NULL), >, 0);
    g_dbus_node_info_unref(info);
    g_dbus_method_invocation_return_value(invocation, g_variant_new("(o)", handle));
    if (g_str_has_suffix(url, "/early")) {
        const char *uris[] = {"pomlet-auth://done?code=owned-only", NULL};
        GVariantBuilder platform;
        g_variant_builder_init(&platform, G_VARIANT_TYPE_VARDICT);
        g_dbus_connection_call(bus, "org.pomlet.Authentication", "/org/pomlet/Authentication",
            "org.freedesktop.Application", "Open", g_variant_new("(^as@a{sv})", uris,
            g_variant_builder_end(&platform)), NULL, G_DBUS_CALL_FLAGS_NO_AUTO_START, 3000, NULL, NULL, NULL);
    } else if (!g_str_has_suffix(url, "/hold")) {
        GVariantBuilder results;
        g_variant_builder_init(&results, G_VARIANT_TYPE_VARDICT);
        g_dbus_connection_emit_signal(bus, sender, handle, "org.freedesktop.portal.Request", "Response",
            g_variant_new("(u@a{sv})", g_str_has_suffix(url, "/deny") ? 1 : 0,
                g_variant_builder_end(&results)), NULL);
    }
    g_free(name);
    g_free(handle);
    g_variant_unref(options);
}

static GVariant *property(GDBusConnection *connection, const char *sender, const char *path,
    const char *interface, const char *name, GError **error, gpointer data)
{
    return g_variant_new_uint32(!strcmp(name, "Opened") ? opened : closed);
}

int main(int argc, char **argv)
{
    bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, NULL);
    if (!bus) return 2;
    if (argc == 2 && !strcmp(argv[1], "--callback-desktop"))
        return g_app_info_launch_default_for_uri("pomlet-auth://done?code=owned-only", NULL, NULL) ? 0 : 1;
    if (argc == 2 && !strcmp(argv[1], "--stats")) {
        GVariant *result = g_dbus_connection_call_sync(bus, "org.freedesktop.portal.Desktop",
            "/org/freedesktop/portal/desktop", "org.freedesktop.DBus.Properties", "GetAll",
            g_variant_new("(s)", "org.freedesktop.portal.OpenURI"), G_VARIANT_TYPE("(a{sv})"),
            G_DBUS_CALL_FLAGS_NO_AUTO_START, 3000, NULL, NULL);
        if (!result) return 1;
        GVariant *values;
        g_variant_get(result, "(@a{sv})", &values);
        guint32 open_count = 0, close_count = 0;
        g_variant_lookup(values, "Opened", "u", &open_count);
        g_variant_lookup(values, "Closed", "u", &close_count);
        printf("%u %u\n", open_count, close_count);
        return 0;
    }
    if (argc == 2 && g_str_has_prefix(argv[1], "--callback-")) {
        const char *uris[] = {!strcmp(argv[1], "--callback-good") ?
            "pomlet-auth://done?code=owned-only" : "unrelated-auth://done?code=owned-only", NULL};
        GVariantBuilder platform;
        g_variant_builder_init(&platform, G_VARIANT_TYPE_VARDICT);
        GVariant *result = g_dbus_connection_call_sync(bus, "org.pomlet.Authentication", "/org/pomlet/Authentication",
            "org.freedesktop.Application", "Open", g_variant_new("(^as@a{sv})", uris,
                g_variant_builder_end(&platform)), NULL, G_DBUS_CALL_FLAGS_NO_AUTO_START, 3000, NULL, NULL);
        if (result) g_variant_unref(result);
        return result ? 0 : 1;
    }
    if (argc != 1) return 2;
    GVariant *ownership = g_dbus_connection_call_sync(bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
        "org.freedesktop.DBus", "RequestName", g_variant_new("(su)", "org.freedesktop.portal.Desktop", 4u),
        G_VARIANT_TYPE("(u)"), G_DBUS_CALL_FLAGS_NONE, 3000, NULL, NULL);
    g_assert_nonnull(ownership);
    guint32 code;
    g_variant_get(ownership, "(u)", &code);
    g_assert_cmpuint(code, ==, 1);
    g_variant_unref(ownership);
    GDBusNodeInfo *info = g_dbus_node_info_new_for_xml("<node><interface name='org.freedesktop.portal.OpenURI'>"
        "<method name='OpenURI'><arg type='s' direction='in'/><arg type='s' direction='in'/>"
        "<arg type='a{sv}' direction='in'/><arg type='o' direction='out'/></method>"
        "<property name='Opened' type='u' access='read'/><property name='Closed' type='u' access='read'/>"
        "</interface></node>", NULL);
    static const GDBusInterfaceVTable vtable = {.method_call = portal_open, .get_property = property};
    g_assert_cmpuint(g_dbus_connection_register_object(bus, "/org/freedesktop/portal/desktop",
        info->interfaces[0], &vtable, NULL, NULL, NULL), >, 0);
    puts("POMLET_TEST_PORTAL_READY");
    fflush(stdout);
    g_main_loop_run(g_main_loop_new(NULL, FALSE));
    return 0;
}
