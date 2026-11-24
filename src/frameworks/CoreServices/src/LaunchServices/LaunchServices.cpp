#include <LaunchServices/LaunchServices.h>
#include <LaunchServices/LaunchServicesPriv.h>
#include <CarbonCore/MacErrors.h>
#include <unistd.h>
#include <sys/wait.h>
#include <string>
#include <memory>
#include <new>
#include <vector>
#include <algorithm>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <sys/stat.h>
#include <stdio.h>
#include <unicode/unistr.h>
#include <CoreServices/UniChar.h>
#include "LSDeliver.h"
#include <os/log.h>

using namespace icu;

extern char** environ;

namespace
{
    const std::string g_scXdgOpenPath = "/usr/bin/xdg-open";
    const std::string g_scXdgMimePath = "/usr/bin/xdg-mime";

    std::string launchApp(const std::string &app, const std::vector<std::string> &args, bool async = false)
    {
        std::string buffer;
        char **argv = new char*[args.size()+1];
        int index=0;
        argv[0] = strdup(app.c_str());
        std::for_each(std::begin(args), std::end(args), [&argv,&index](const std::string &arg)
        {
            argv[++index] = strdup(arg.c_str());
        });
        argv[++index] = 0;

        int pipes[2];
        pipe(pipes);

        pid_t newPid = fork();

        if (newPid == 0) {
            if (!async) {
                close(pipes[0]);
                dup2(pipes[1], 1);
                close(pipes[1]);
            }
            // close stdin
            close(0);
            execv(argv[0], reinterpret_cast<char *const*>(argv));
            perror("Unable to launch process");
            exit(20);
        }
        else if( newPid > 0 ) {
			int status;

            close(pipes[1]);
            if (!async) {
                char cBuffer[1024];

                while(read(pipes[0], cBuffer,sizeof(cBuffer)) != 0) {
                    buffer += cBuffer;
                }
                buffer +='\0';
                wait(&status);
            }
        }
        for(std::size_t i = 0;i< args.size()+1;++i){
            free(argv[i]);
        }
        delete[] (argv);

        return buffer;
    }

    std::string mimeForFile(const std::string &url)
    {
        std::vector<std::string> args {"query", "filetype",url};
        std::string out = launchApp(g_scXdgMimePath,args);

        return out;
    }

    std::string getDefaultApplication(std::string mimeType)
    {
        return launchApp(g_scXdgMimePath,std::vector<std::string> {"query","default", mimeType});
    }
}


// in FileManager.cpp
bool FSRefMakePath(const FSRef* ref, std::string& out);

OSStatus LSInit(LSInitializeFlags flags)
{
	return noErr;
}

OSStatus LSTerm(void)
{
	return noErr;
}

static bool copyUTF8String(CFStringRef value, std::string &result)
{
    if (value == nullptr || CFGetTypeID(value) != CFStringGetTypeID())
        return false;

    CFIndex length = CFStringGetLength(value);
    for (CFIndex index = 0; index < length; index++) {
        if (CFStringGetCharacterAtIndex(value, index) == 0)
            return false;
    }

    CFIndex capacity = CFStringGetMaximumSizeForEncoding(length,
                                                        kCFStringEncodingUTF8);
    if (capacity < 0)
        return false;

    std::vector<char> buffer(capacity + 1);
    if (!CFStringGetCString(value, buffer.data(), buffer.size(), kCFStringEncodingUTF8))
        return false;

    result = buffer.data();
    return true;
}

static OSStatus launchExecutable(const std::string &exePath,
                                 const LSApplicationParameters *appParams,
                                 pid_t *outPid)
{
    std::vector<std::string> arguments;
    if (appParams->argv != nullptr) {
        CFIndex count = CFArrayGetCount(appParams->argv);
        for (CFIndex index = 0; index < count; index++) {
            std::string argument;
            if (!copyUTF8String((CFStringRef)CFArrayGetValueAtIndex(appParams->argv, index), argument))
                return paramErr;
            arguments.push_back(std::move(argument));
        }
    } else {
        arguments.push_back(exePath);
    }
    if (arguments.empty())
        return paramErr;

    std::vector<char *> argv;
    for (auto &argument : arguments)
        argv.push_back(argument.data());
    argv.push_back(nullptr);

    struct Environment {
        bool valid = true;
        std::vector<std::string> values;
    } environment;
    std::vector<char *> envp;
    if (appParams->environment != nullptr) {
        CFDictionaryApplyFunction(appParams->environment,
            [](const void *key, const void *value, void *context) {
                auto &environment = *static_cast<Environment *>(context);
                std::string name, entry;
                if (!copyUTF8String((CFStringRef)key, name) ||
                    !copyUTF8String((CFStringRef)value, entry) ||
                    name.empty() || name.find('=') != std::string::npos) {
                    environment.valid = false;
                    return;
                }
                environment.values.push_back(name + "=" + entry);
            }, &environment);
        if (!environment.valid)
            return paramErr;

        for (auto &entry : environment.values)
            envp.push_back(entry.data());
        envp.push_back(nullptr);
    }

    int pipefds[2];
    if (pipe(pipefds) != 0)
        return makeOSStatus(errno);
    if (fcntl(pipefds[1], F_SETFD, FD_CLOEXEC) == -1) {
        int error = errno;
        close(pipefds[0]);
        close(pipefds[1]);
        return makeOSStatus(error);
    }

    pid_t pid = fork();
    if (pid == -1) {
        int error = errno;
        close(pipefds[0]);
        close(pipefds[1]);
        return makeOSStatus(error);
    }
    if (pid == 0) {
        close(pipefds[0]);
        execve(exePath.c_str(), argv.data(),
               appParams->environment != nullptr ? envp.data() : environ);
        int error = errno;
        while (write(pipefds[1], &error, sizeof(error)) == -1 && errno == EINTR) {}
        _exit(127);
    }

    close(pipefds[1]);
    int error;
    ssize_t count;
    do {
        count = read(pipefds[0], &error, sizeof(error));
    } while (count == -1 && errno == EINTR);
    int readError = errno;
    close(pipefds[0]);

    if (count == 0) {
        if (outPid != nullptr)
            *outPid = pid;
        return noErr; // The close-on-exec pipe confirms executable loading.
    }
    if (count == sizeof(error)) {
        int status;
        while (waitpid(pid, &status, 0) == -1 && errno == EINTR) {}
        return makeOSStatus(error);
    }
    return makeOSStatus(count < 0 ? readError : EIO);
}

// Application FSRefs may name bundle directories; CFBundle finds the executable.
static OSStatus resolveApplicationExecutable(std::string &exePath)
{
    struct stat info;
    if (stat(exePath.c_str(), &info) != 0)
        return makeOSStatus(errno);
    if (!S_ISDIR(info.st_mode))
        return noErr;

    CFURLRef bundleURL = CFURLCreateFromFileSystemRepresentation(
        kCFAllocatorDefault, (const UInt8 *)exePath.c_str(), exePath.size(), true);
    CFBundleRef bundle = bundleURL ? CFBundleCreate(kCFAllocatorDefault, bundleURL) : nullptr;
    CFURLRef executableURL = bundle ? CFBundleCopyExecutableURL(bundle) : nullptr;
    UInt8 path[PATH_MAX];
    Boolean gotPath = executableURL && CFURLGetFileSystemRepresentation(
        executableURL, true, path, sizeof(path));
    if (executableURL)
        CFRelease(executableURL);
    if (bundle)
        CFRelease(bundle);
    if (bundleURL)
        CFRelease(bundleURL);
    if (!gotPath)
        return kLSNoExecutableErr;

    exePath = (const char *)path;
    return noErr;
}

static OSStatus launchExecutableAtPath(const char *path, const LSApplicationParameters *appParams,
                                       pid_t *outPid)
{
    if (path == nullptr || path[0] != '/')
        return paramErr;

    if (access(path, X_OK) != 0)
        return makeOSStatus(errno);

    LSApplicationParameters parameters = {};
    try {
        return launchExecutable(path, appParams != nullptr ? appParams : &parameters, outPid);
    } catch (const std::bad_alloc &) {
        return makeOSStatus(ENOMEM);
    }
}

OSStatus LSOpenApplication(const LSApplicationParameters *appParams, ProcessSerialNumber *outPSN)
{
    if (appParams == nullptr || appParams->application == nullptr)
        return paramErr;

    std::string executable;
    if (!FSRefMakePath(appParams->application, executable))
        return fnfErr;

    std::string bundlePath = executable;
    OSStatus status = resolveApplicationExecutable(executable);
    if (status != noErr)
        return status;

    // A running instance of the application gets the initial event (or, without one, a reopen) instead of a launch.
    if (!(appParams->flags & kLSLaunchNewInstance) && bundlePath != executable) {
        CFURLRef bundleURL = CFURLCreateFromFileSystemRepresentation(kCFAllocatorDefault,
            (const UInt8 *)bundlePath.c_str(), bundlePath.size(), true);
        pid_t running = bundleURL ? _LSFindRunningApplication(bundleURL) : 0;
        if (bundleURL)
            CFRelease(bundleURL);
        if (running > 0) {
            status = appParams->initialEvent ? _LSDeliverEvent(appParams->initialEvent, running, false)
                : _LSDeliverReopenEvent(running);
            if (status == noErr && outPSN != nullptr) {
                outPSN->highLongOfPSN = 0;
                outPSN->lowLongOfPSN = running;
            }
            return status;
        }
    }

    pid_t pid = 0;
    status = launchExecutableAtPath(executable.c_str(), appParams, &pid);
    if (status != noErr)
        return status;

    // The initial event is the new process's first event.
    if (appParams->initialEvent) {
        OSStatus delivered = _LSDeliverEvent(appParams->initialEvent, pid, true);
        if (delivered != noErr)
            os_log_error(OS_LOG_DEFAULT, "LaunchServices: could not deliver the initial event to process %d: %d",
                (int) pid, (int) delivered);
    }
    if (outPSN != nullptr) {
        // Matches HIServices GetProcessForPID.
        outPSN->highLongOfPSN = 0;
        outPSN->lowLongOfPSN = pid;
    }
    return status;
}

OSStatus _LSLaunchExecutableAtPath(const char *path, const LSApplicationParameters *appParams)
{
    return launchExecutableAtPath(path, appParams, nullptr);
}

/*OSStatus LSOpenCFURLRef(CFURLRef inURL, CFURLRef *outLaunchedURL)
{
	// TODO: use 'xdg-mime query' and 'xdg-mime default' to determine the app?

    const char *str = CFStringGetCStringPtr(CFURLGetString(inURL),CFStringGetSystemEncoding());
    std::vector<std::string> args;
    args.push_back(str);
    launchApp(g_scXdgOpenPath,args);
    outLaunchedURL = nullptr;
	return unimpErr;
}*/

OSStatus LSGetExtensionInfo(UniCharCount inNameLen, const UniChar* inNameBuffer, UniCharCount *outExtStartIndex)
{
	if (!outExtStartIndex)
		return paramErr;

	UnicodeString str((const char*) inNameBuffer, inNameLen*2, UNICHAR_ENCODING);
	int32_t pos = str.lastIndexOf('.');

	if (pos == -1)
		*outExtStartIndex = inNameLen;
	else
		*outExtStartIndex = pos;

	return noErr;
}

// TODO: See https://gist.github.com/zorgiepoo/d751cba19a0167a589a2

/*
OSStatus _LSOpenURLsWithRole(CFArrayRef inURLs, LSRolesMask inRole, void *unknown)
{
	CFURLRef url = CFArrayGetValueAtIndex(inURLs, 0);
	LSOpenCFURLRef(url, NULL);
	return noErr;
}
*/

CFStringRef LSUserApplicationType = CFSTR("User");
CFStringRef LSSystemApplicationType = CFSTR("System");
CFStringRef LSInternalApplicationType = CFSTR("Internal");
CFStringRef LSPlugInKitType = CFSTR("PluginKitPlugin");
CFStringRef LSVPNPluginType = CFSTR("VPNPlugin");


