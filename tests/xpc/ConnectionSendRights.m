#import <Foundation/Foundation.h>
#include <xpc/xpc.h>
#include <assert.h>
#include <stdio.h>
#include <unistd.h>

int main(int argc, char **argv) {
    @autoreleasepool {
        alarm(15);
        dispatch_queue_t queue = NULL;
        if (argc > 1 && strcmp(argv[1], "workloop") == 0) {
            queue = (dispatch_queue_t)dispatch_workloop_create("org.pomlet.xpc-replies");
        }

        xpc_connection_t listener = xpc_connection_create(NULL, NULL);
        assert(listener);
        xpc_connection_set_event_handler(listener, ^(xpc_object_t peer) {
            if (xpc_get_type(peer) != XPC_TYPE_CONNECTION) {
                return;
            }

            xpc_connection_set_target_queue(peer, queue);
            xpc_connection_set_event_handler(peer, ^(xpc_object_t message) {
                if (xpc_get_type(message) != XPC_TYPE_DICTIONARY) {
                    return;
                }

                xpc_object_t reply = xpc_dictionary_create_reply(message);
                assert(reply);
                xpc_dictionary_set_uint64(reply, "sequence",
                    xpc_dictionary_get_uint64(message, "sequence"));
                xpc_connection_send_message(peer, reply);
                xpc_release(reply);
            });
            xpc_connection_activate(peer);
        });
        xpc_connection_activate(listener);

        // Both ends live in this task, so a transferred receive right remains
        // visible here after check-in. Successful send cleanup must not destroy it.
        xpc_endpoint_t endpoint = xpc_endpoint_create(listener);
        assert(endpoint);
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            for (unsigned index = 0; index < 16; index++) {
                @autoreleasepool {
                    xpc_connection_t client = xpc_connection_create_from_endpoint(endpoint);
                    assert(client);
                    xpc_connection_set_event_handler(client, ^(xpc_object_t event) {
                        (void)event;
                    });
                    xpc_connection_activate(client);

                    xpc_object_t message = xpc_dictionary_create(NULL, NULL, 0);
                    xpc_dictionary_set_uint64(message, "sequence", index);
                    xpc_object_t reply = xpc_connection_send_message_with_reply_sync(client, message);
                    assert(xpc_get_type(reply) == XPC_TYPE_DICTIONARY);
                    assert(xpc_dictionary_get_uint64(reply, "sequence") == index);

                    xpc_release(reply);
                    xpc_release(message);
                    xpc_connection_cancel(client);
                    xpc_release(client);
                }
            }

            xpc_release(endpoint);
            puts("XPC CONNECTION SEND RIGHTS PASS sixteen round trips");
            exit(0);
        });
        dispatch_main();
    }
}
