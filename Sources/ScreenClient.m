#import "VirtualScreen.h"
#import <errno.h>
#import <fcntl.h>
#import <mach-o/dyld.h>
#import <math.h>
#import <poll.h>
#import <signal.h>
#import <string.h>
#import <unistd.h>

static BOOL clientError(NSError **error, NSString *description) {
    if (error) {
        *error = [NSError errorWithDomain:@"local.retinadesk.display-client" code:1
                                 userInfo:@{NSLocalizedDescriptionKey: description}];
    }
    return NO;
}

static NSURL *currentExecutable(void) {
    // argv[0] can be relative, and a diagnostic tool can be inside an app bundle.
    uint32_t size = 0;
    _NSGetExecutablePath(NULL, &size);
    NSMutableData *buffer = [NSMutableData dataWithLength:size];
    if (size && _NSGetExecutablePath(buffer.mutableBytes, &size) == 0) {
        return [NSURL fileURLWithFileSystemRepresentation:buffer.bytes isDirectory:NO relativeToURL:nil];
    }
    return NSBundle.mainBundle.executableURL;
}

static NSData *readReply(int fd, NSError **error) {
    NSMutableData *line = [NSMutableData data];
    NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 45.0;
    while (line.length < 16384) {
        double remaining = deadline - NSProcessInfo.processInfo.systemUptime;
        struct pollfd descriptor = {.fd = fd, .events = POLLIN};
        int ready = remaining > 0 ? poll(&descriptor, 1, (int)ceil(remaining * 1000.0)) : 0;
        if (ready < 0 && errno == EINTR) continue;
        if (ready == 0) {
            clientError(error, @"等待显示器进程确认分辨率超时。");
            return nil;
        }
        if (ready < 0) break;
        char data[1024];
        ssize_t count = read(fd, data, sizeof(data));
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) break;
        char *newline = memchr(data, '\n', (size_t)count);
        size_t length = newline ? (size_t)(newline - data) : (size_t)count;
        [line appendBytes:data length:length];
        if (newline) return line;
    }
    clientError(error, @"显示器进程中断或返回了无效的响应。");
    return nil;
}

@implementation VirtualScreen {
    BOOL _testing;
    NSTask *_host;
    NSFileHandle *_commands;
    NSFileHandle *_replies;
    dispatch_semaphore_t _exited;
    CGDirectDisplayID _identifier;
    NSString *_lastStatus;
    VSProfile _lastProfile;
}

- (instancetype)initForTesting {
    if ((self = [self init])) _testing = YES;
    return self;
}

- (CGDirectDisplayID)displayID {
    @synchronized (self) {
        return _host.running ? _identifier : kCGNullDirectDisplay;
    }
}

- (NSString *)statusTextWithProfile:(VSProfile *)profile {
    @synchronized (self) {
        if (profile) *profile = (VSProfile)-1;
        if (!_host.running || !_identifier) return VSScreenStatus(kCGNullDirectDisplay);
        CGDisplayModeRef mode = CGDisplayCopyDisplayMode(_identifier);
        if (mode) {
            VSProfileForMode(mode, profile);
            NSString *status = VSDescribeMode(mode);
            CGDisplayModeRelease(mode);
            return status;
        }
        // The display host can see a recreated screen before its parent can.
        if (_lastStatus.length) {
            if (profile) *profile = _lastProfile;
            return [@"上次确认：" stringByAppendingString:_lastStatus];
        }
        return VSDescribeMode(NULL);
    }
}

- (void)closeHost {
    [_commands closeAndReturnError:NULL];  // EOF releases the screen even if the parent is killed.
    _commands = nil;
    if (_host.running && dispatch_semaphore_wait(_exited, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)) != 0) {
        [_host terminate];
        if (_host.running && dispatch_semaphore_wait(_exited, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)) != 0) {
            if (_host.running) kill(_host.processIdentifier, SIGKILL);
            dispatch_semaphore_wait(_exited, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC));
        }
    }
    [_replies closeAndReturnError:NULL];
    _replies = nil;
    _host = nil;
    _exited = nil;
    _identifier = kCGNullDirectDisplay;
    _lastStatus = nil;
    _lastProfile = (VSProfile)-1;
}

- (BOOL)startHost:(NSError **)error {
    if (_host.running) return YES;
    [self closeHost];
    NSURL *executable = currentExecutable();
    if (!executable) return clientError(error, @"无法找到 RetinaDesk 可执行文件。");

    NSPipe *commands = [NSPipe pipe];
    NSPipe *replies = [NSPipe pipe];
    // The parent must remain alive if its helper quits just before a write.
    // Keep the parent's pipe ends private when it launches any further tasks.
    int writer = commands.fileHandleForWriting.fileDescriptor;
    int reader = replies.fileHandleForReading.fileDescriptor;
    if (!commands || !replies || fcntl(writer, F_SETNOSIGPIPE, 1) == -1 ||
        fcntl(writer, F_SETFD, FD_CLOEXEC) == -1 || fcntl(reader, F_SETFD, FD_CLOEXEC) == -1) {
        return clientError(error, @"无法建立与显示器进程的通信管道。");
    }
    NSTask *task = [NSTask new];
    task.executableURL = executable;
    task.arguments = @[_testing ? @"--test-display-host" : @"--display-host"];
    task.standardInput = commands;
    task.standardOutput = replies;
    dispatch_semaphore_t exited = dispatch_semaphore_create(0);
    task.terminationHandler = ^(NSTask * __unused finished) { dispatch_semaphore_signal(exited); };
    if (![task launchAndReturnError:error]) return NO;
    _host = task;
    _exited = exited;
    _commands = commands.fileHandleForWriting;
    _replies = replies.fileHandleForReading;
    return YES;
}

- (BOOL)activateProfile:(VSProfile)profile error:(NSError **)error {
    @synchronized (self) {
        NSString *token = VSProfileToken(profile);
        if (!token.length) return clientError(error, @"无法识别此显示模式。");
        if (![self startHost:error]) return NO;
        NSData *command = [[token stringByAppendingString:@"\n"] dataUsingEncoding:NSASCIIStringEncoding];
        // One outstanding request, always smaller than PIPE_BUF.
        ssize_t written;
        do {
            written = write(_commands.fileDescriptor, command.bytes, command.length);
        } while (written < 0 && errno == EINTR);
        if (written != (ssize_t)command.length) {
            [self closeHost];
            return clientError(error, @"显示器进程已断开。");
        }
        NSData *line = readReply(_replies.fileDescriptor, error);
        if (!line) {
            [self closeHost];
            return NO;
        }
        NSDictionary *reply = [NSJSONSerialization JSONObjectWithData:line options:0 error:NULL];
        if (![reply isKindOfClass:NSDictionary.class] || ![reply[@"ok"] isKindOfClass:NSNumber.class] ||
            ![reply[@"id"] isKindOfClass:NSNumber.class] || [reply[@"id"] unsignedLongLongValue] > UINT32_MAX ||
            ([reply[@"ok"] boolValue] && ![reply[@"id"] unsignedIntValue])) {
            [self closeHost];
            return clientError(error, @"显示器进程返回了无效的状态。");
        }
        _identifier = [reply[@"id"] unsignedIntValue];
        _lastStatus = [reply[@"status"] isKindOfClass:NSString.class] ? [reply[@"status"] copy] : nil;
        _lastProfile = (VSProfile)-1;
        NSString *reportedToken = reply[@"profile"];
        if ([reportedToken isKindOfClass:NSString.class]) VSProfileFromToken(reportedToken, &_lastProfile);
        if ([reply[@"ok"] boolValue]) return YES;
        if (!_identifier) [self closeHost];
        NSString *reason = reply[@"error"];
        return clientError(error, [reason isKindOfClass:NSString.class] ? reason : @"无法启用请求的显示模式。");
    }
}

- (void)stop {
    @synchronized (self) {
        [self closeHost];
    }
}

- (void)dealloc {
    [self closeHost];
}
@end
