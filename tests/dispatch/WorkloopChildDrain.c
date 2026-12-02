#include <dispatch/dispatch.h>
#include <assert.h>
#include <stdio.h>
#include <unistd.h>

int main(void) {
    alarm(10);
    dispatch_workloop_t workloop = dispatch_workloop_create("org.pomlet.workloop-drain");
    dispatch_queue_t child = dispatch_queue_create_with_target(
        "org.pomlet.workloop-child", NULL, (dispatch_queue_t)workloop);
    dispatch_group_t group = dispatch_group_create();
    dispatch_suspend(child);

    __block unsigned completed = 0;
    for (unsigned index = 0; index < 4; index++) {
        dispatch_group_async(group, child, ^{
            assert(completed == index);
            completed++;
        });
    }
    dispatch_resume(child);

    assert(dispatch_group_wait(group, DISPATCH_TIME_FOREVER) == 0);
    assert(completed == 4);
    dispatch_release(group);
    dispatch_release(child);
    dispatch_release(workloop);
    puts("WORKLOOP CHILD DRAIN PASS four ordered callbacks");
    return 0;
}
