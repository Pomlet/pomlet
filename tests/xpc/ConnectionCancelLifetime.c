// Match C clients such as authd: copied blocks do not retain peer captures.
#define OS_OBJECT_USE_OBJC 0
#include <xpc/xpc.h>
#include <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int main(void)
{
    alarm(15);
    setbuf(stdout, NULL);
    dispatch_semaphore_t cancelled = dispatch_semaphore_create(0);
    dispatch_queue_t callbackQueue = dispatch_queue_create("org.pomlet.cancel-callback", NULL);
    xpc_connection_t listener = xpc_connection_create(NULL, NULL);
    assert(listener);
    xpc_connection_set_event_handler(listener, ^(xpc_object_t peer) {
        if (xpc_get_type(peer) != XPC_TYPE_CONNECTION) return;

        xpc_connection_set_event_handler(peer, ^(xpc_object_t event) {
            if (event == XPC_ERROR_CONNECTION_INVALID) {
                xpc_retain(peer);
                dispatch_async(callbackQueue, ^{
                    assert(xpc_get_type(peer) == XPC_TYPE_CONNECTION);
                    xpc_release(peer);
                    dispatch_semaphore_signal(cancelled);
                });
            } else if (xpc_get_type(event) == XPC_TYPE_DICTIONARY) {
                xpc_object_t reply = xpc_dictionary_create_reply(event);
                assert(reply);
                xpc_connection_send_message(peer, reply);
                xpc_release(reply);
            }
        });
        xpc_connection_activate(peer);
    });
    xpc_connection_activate(listener);
    xpc_endpoint_t endpoint = xpc_endpoint_create(listener);
    assert(endpoint);

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        puts("XPC CANCELLATION LIFETIME BEGIN");
        for (unsigned i = 0; i < 8; ++i) {
            xpc_connection_t client = xpc_connection_create_from_endpoint(endpoint);
            assert(client);
            xpc_connection_set_event_handler(client, ^(xpc_object_t event) {});
            xpc_connection_activate(client);
            xpc_object_t message = xpc_dictionary_create(NULL, NULL, 0);
            xpc_object_t reply = xpc_connection_send_message_with_reply_sync(client, message);
            assert(xpc_get_type(reply) == XPC_TYPE_DICTIONARY);
            xpc_release(reply);
            xpc_release(message);
            xpc_connection_cancel(client);
            xpc_release(client);
            assert(dispatch_semaphore_wait(cancelled, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)) == 0);
        }
        puts("XPC CANCELLATION LIFETIME PASS eight retained callbacks");
        exit(0);
    });
    dispatch_main();
}
