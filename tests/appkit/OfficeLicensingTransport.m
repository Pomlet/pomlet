#import <Foundation/Foundation.h>
#include <arpa/inet.h>
#include <dlfcn.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

static int listener = -1;
static _Atomic(BOOL) stopProvider, providerRequest, providerBody, providerReply;
static double processStart;
static BOOL emptyReply;

static void phase(const char *name) {
    struct timeval now;
    gettimeofday(&now, NULL);
    printf("OFFICE LICENSING phase=%s elapsed=%.2f\n", name,
        now.tv_sec + now.tv_usec / 1000000.0 - processStart);
}

static void *serveFault(void *unused) {
    while (!atomic_load(&stopProvider)) {
        fd_set ready;
        FD_ZERO(&ready);
        FD_SET(listener, &ready);
        struct timeval interval = {0, 200000};
        if (select(listener + 1, &ready, NULL, NULL, &interval) <= 0) continue;
        struct sockaddr_in peer;
        socklen_t peerLength = sizeof(peer);
        int connection = accept(listener, (struct sockaddr *)&peer, &peerLength);
        if (connection < 0) break;

        int one = 1;
        setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
        struct timeval timeout = {3, 0};
        setsockopt(connection, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
        char input[16384] = {0};
        // The client has no identity and uses only this fixture's fake product.
        // Never print request headers, bodies, or any diagnostic error object.
        size_t used = 0, contentLength = 0;
        char *body = NULL;
        while (used < sizeof(input) - 1) {
            ssize_t count = recv(connection, input + used, sizeof(input) - 1 - used, 0);
            if (count <= 0) break;
            used += count;
            input[used] = 0;
            body = strstr(input, "\r\n\r\n");
            if (!body) continue;
            body += 4;
            for (char *line = input; line < body; ) {
                if (!strncasecmp(line, "Content-Length:", 15))
                    contentLength = strtoul(line + 15, NULL, 10);
                char *next = strstr(line, "\r\n");
                if (!next) break;
                line = next + 2;
            }
            if (used - (size_t)(body - input) >= contentLength) break;
        }
        atomic_store(&providerRequest, used > 0);
        atomic_store(&providerBody, body && strstr(body, "owned-not-a-product") != NULL);
        const char fault[] =
            "<?xml version=\"1.0\"?><s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\">"
            "<s:Body><s:Fault><faultcode>s:Server</faultcode>"
            "<faultstring>Owned transport test fault</faultstring></s:Fault></s:Body></s:Envelope>";
        const char empty[] =
            "<s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" "
            "xmlns:i=\"http://www.w3.org/2001/XMLSchema-instance\"><s:Body>"
            "<GetEntitlementForMachineKeyResponse xmlns=\"http://schemas.microsoft.com/office/licensingservice/API/2012/01/ClientApi\">"
            "<Entitlement i:nil=\"true\"/></GetEntitlementForMachineKeyResponse></s:Body></s:Envelope>";
        const char *payload = emptyReply ? empty : fault;
        char response[2048];
        int length = snprintf(response, sizeof(response),
            "HTTP/1.1 %s\r\nContent-Type: text/xml; charset=utf-8\r\n"
            "Content-Length: %zu\r\nConnection: close\r\n\r\n%s",
            emptyReply ? "200 OK" : "500 Internal Server Error", strlen(payload), payload);
        size_t sent = 0;
        while (sent < (size_t)length) {
            ssize_t count = send(connection, response + sent, (size_t)length - sent, 0);
            if (count <= 0) break;
            sent += count;
        }
        atomic_store(&providerReply, sent == (size_t)length);
        close(connection);
        break;
    }
    return NULL;
}

int main(int argc, const char **argv) {
    if (argc != 1 && (argc != 2 || strcmp(argv[1], "--empty-result"))) return 2;
    emptyReply = argc == 2;
    alarm(75);
    setvbuf(stdout, NULL, _IOLBF, 0);
    struct timeval began;
    gettimeofday(&began, NULL);
    processStart = began.tv_sec + began.tv_usec / 1000000.0;
    @autoreleasepool {
        // Cache APIs can synchronize whole credential buckets. Run this fixture
        // only in the disposable prefix, even though it never supplies an account.
        if (!getenv("POMLET_OWNED_CACHE_PREFIX") ||
            ![[NSFileManager defaultManager] fileExistsAtPath:@"/private/var/db/pomlet-owned-cache-marker"]) return 2;
        phase("isolated");
        if (![[NSBundle bundleWithPath:@"/Applications/Microsoft Word 16.113.4.app/Contents/Frameworks/mso30.framework"] load]) return 2;
        phase("loaded");
        alarm(30);
        const char *traceGate = getenv("POMLET_OWNED_TRACE_GATE");
        if (traceGate && strcmp(traceGate, "/private/var/db/pomlet-owned-licensing-trace-go")) return 2;

        typedef void (*Lifecycle)(void *);
        typedef void (*StoreLifecycle)(void);
        typedef void *(*StoreInstance)(void);
        typedef int32_t (*Initialize)(void *, const uint16_t *);
        typedef int32_t (*Request)(void *, uint16_t *, void **);
        Lifecycle construct = (Lifecycle)dlsym(RTLD_DEFAULT, "_ZN14LicenseService12OlsInterfaceC1Ev");
        Lifecycle destroy = (Lifecycle)dlsym(RTLD_DEFAULT, "_ZN14LicenseService12OlsInterfaceD1Ev");
        Initialize initialize = (Initialize)dlsym(RTLD_DEFAULT, "_ZN14LicenseService12OlsInterface10InitializeEPKw");
        Request request = (Request)dlsym(RTLD_DEFAULT, "_ZN14LicenseService12OlsInterface21GetEntitlementForPid4EPwPP14OlsEntitlement");
        StoreLifecycle startStore = (StoreLifecycle)dlsym(RTLD_DEFAULT, "_ZN16IOfficeCredStore12InitInstanceEv");
        StoreLifecycle stopStore = (StoreLifecycle)dlsym(RTLD_DEFAULT, "_ZN16IOfficeCredStore14UninitInstanceEv");
        StoreInstance storeInstance = (StoreInstance)dlsym(RTLD_DEFAULT, "_ZN16IOfficeCredStore11TheInstanceEv");
        if (!construct || !destroy || !initialize || !request || !startStore || !stopStore || !storeInstance) return 2;
        phase("symbols");

        listener = socket(AF_INET, SOCK_STREAM, 0);
        struct sockaddr_in address = {0};
        address.sin_len = sizeof(address);
        address.sin_family = AF_INET;
        address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        socklen_t addressLength = sizeof(address);
        if (listener < 0 || bind(listener, (struct sockaddr *)&address, sizeof(address)) ||
            listen(listener, 1) || getsockname(listener, (struct sockaddr *)&address, &addressLength)) return 2;
        pthread_t provider;
        if (pthread_create(&provider, NULL, serveFault, NULL)) { close(listener); return 2; }

        NSString *endpoint = [NSString stringWithFormat:@"http://127.0.0.1:%u/owned-licensing-fault", ntohs(address.sin_port)];
        uint16_t endpointUTF16[128] = {0};
        [endpoint getCharacters:endpointUTF16 range:NSMakeRange(0, endpoint.length)];
        uint16_t product[] = {'o','w','n','e','d','-','n','o','t','-','a','-','p','r','o','d','u','c','t',0};
        // Installed allocator mso30+0x20bc8a allocates 0xc8 bytes for this object.
        void *service = calloc(1, 0xc8);
        BOOL constructed = NO, storeStarted = NO, passed = NO;
        @try {
            if (!service) return 2;
            // SOAP proxy detection consults Office's credential-store singleton
            // even for this anonymous loopback endpoint. Use the real bootstrap
            // only in this fixture's empty, disposable prefix.
            if (storeInstance()) return 2;
            startStore();
            storeStarted = storeInstance() != NULL;
            if (!storeStarted) return 2;
            phase("store-started");
            construct(service);
            constructed = YES;
            phase("constructed");
            if (traceGate) {
                alarm(45);
                phase("trace-ready");
                while (access(traceGate, F_OK)) usleep(20000);
            }
            int32_t status = initialize(service, endpointUTF16);
            printf("OFFICE LICENSING initialized=%d status=0x%08x\n", status >= 0, (uint32_t)status);
            if (status >= 0) {
                alarm(20);
                void *entitlement = NULL;
                status = request(service, product, &entitlement);
                // Exact status distinguishes parsed replies from local failure.
                // Neither response contains a licence or an activation grant.
                uint32_t expected = emptyReply ? 0 : 0x803d0013;
                passed = (uint32_t)status == expected && entitlement == NULL &&
                    atomic_load(&providerRequest) && atomic_load(&providerBody) && atomic_load(&providerReply);
                printf("OFFICE LICENSING expectedStatus=0x%08x status=0x%08x request=%d ownedBody=%d reply=%d entitlement=%d\n",
                    expected, (uint32_t)status, atomic_load(&providerRequest), atomic_load(&providerBody),
                    atomic_load(&providerReply), entitlement != NULL);
            }
        } @catch (NSException *exception) {
            printf("OFFICE LICENSING exception=1\n");
        } @finally {
            if (constructed) destroy(service);
            if (storeStarted) stopStore();
            free(service);
            atomic_store(&stopProvider, YES);
            pthread_join(provider, NULL);
            close(listener);
        }
        if (traceGate) {
            phase("trace-complete");
            while (!access(traceGate, F_OK)) usleep(20000);
        }
        return passed ? 0 : 1;
    }
}
