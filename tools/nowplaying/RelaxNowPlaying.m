// Relax: 맥 전체 '지금 재생 중' 정보를 읽는 작은 모듈.
//
// macOS 15.4 부터 일반 앱은 MediaRemote(비공개)를 읽지 못하고, macOS 27 에서는 osascript 길도 막혔다.
// 애플이 서명한 /usr/bin/perl 은 아직 읽을 수 있어서, 앱은 이 모듈을 perl 로 띄운다(relax-now-playing.pl).
//   relax_stream  : 0.5초마다 확인해 바뀌면 한 줄 JSON 을 내보낸다. 앱(부모)이 꺼지면 같이 끝난다.
//   relax_command : 환경 변수 RELAX_COMMAND 번호의 재생 명령을 보낸다(0 재생, 1 멈춤, 2 토글, 4 다음, 5 이전).
//   relax_seek    : 환경 변수 RELAX_SEEK(초) 위치로 옮긴다.
//
// 다시 만들기: tools/nowplaying/build.sh
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <unistd.h>

typedef void (*MRGetInfo)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*MRGetIsPlaying)(dispatch_queue_t, void (^)(Boolean));
typedef void (*MRGetClient)(dispatch_queue_t, void (^)(id));
typedef CFStringRef (*MRClientBundleID)(id);
typedef CFStringRef (*MRClientDisplayName)(id);
typedef Boolean (*MRSendCommand)(int, CFDictionaryRef);

static void *mr(const char *name) {
    static void *handle;
    if (!handle) handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    return handle ? dlsym(handle, name) : NULL;
}

static void writeLine(NSDictionary *object) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (!data) return;
    fwrite(data.bytes, 1, data.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static id jsonValue(id value) {
    if (!value) return [NSNull null];
    if ([value isKindOfClass:NSString.class] || [value isKindOfClass:NSNumber.class]) return value;
    return [value description];
}

void relax_stream(void) {
    MRGetInfo getInfo = (MRGetInfo)mr("MRMediaRemoteGetNowPlayingInfo");
    MRGetIsPlaying getIsPlaying = (MRGetIsPlaying)mr("MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    MRGetClient getClient = (MRGetClient)mr("MRMediaRemoteGetNowPlayingClient");
    MRClientBundleID clientBundleID = (MRClientBundleID)mr("MRNowPlayingClientGetBundleIdentifier");
    MRClientDisplayName clientName = (MRClientDisplayName)mr("MRNowPlayingClientGetDisplayName");
    if (!getInfo || !getIsPlaying) {
        writeLine(@{@"error": @"MediaRemote 를 찾지 못했어요"});
        return;
    }
    dispatch_queue_t queue = dispatch_queue_create("relax.nowplaying", DISPATCH_QUEUE_SERIAL);
    pid_t parent = getppid();
    NSString *lastKey = @"";
    NSString *lastArtworkID = @"";
    NSString *lastTrack = @"";
    NSDate *lastSent = [NSDate distantPast];

    while (getppid() == parent) {
        @autoreleasepool {
            __block NSDictionary *info = nil;
            __block BOOL playing = NO;
            __block NSString *bundleID = nil;
            __block NSString *appName = nil;
            dispatch_semaphore_t done = dispatch_semaphore_create(0);
            getInfo(queue, ^(CFDictionaryRef dict) {
                info = [(__bridge NSDictionary *)dict copy];
                dispatch_semaphore_signal(done);
            });
            dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC));
            getIsPlaying(queue, ^(Boolean value) {
                playing = value;
                dispatch_semaphore_signal(done);
            });
            dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC));
            if (getClient && clientBundleID) {
                getClient(queue, ^(id client) {
                    if (client) {
                        bundleID = [(__bridge NSString *)clientBundleID(client) copy];
                        if (clientName) appName = [(__bridge NSString *)clientName(client) copy];
                    }
                    dispatch_semaphore_signal(done);
                });
                dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC));
            }

            NSMutableDictionary *out = [NSMutableDictionary dictionary];
            out[@"playing"] = @(playing);
            out[@"bundle"] = jsonValue(bundleID);
            out[@"app"] = jsonValue(appName);
            NSString *title = info[@"kMRMediaRemoteNowPlayingInfoTitle"];
            out[@"title"] = jsonValue(title);
            out[@"artist"] = jsonValue(info[@"kMRMediaRemoteNowPlayingInfoArtist"]);
            out[@"album"] = jsonValue(info[@"kMRMediaRemoteNowPlayingInfoAlbum"]);
            out[@"duration"] = jsonValue(info[@"kMRMediaRemoteNowPlayingInfoDuration"]);
            out[@"rate"] = jsonValue(info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"]);
            // 재생 위치는 Timestamp 시각 기준이라, 지금 시각으로 옮겨서 보낸다.
            NSNumber *elapsed = info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"];
            NSDate *stamp = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
            if (elapsed) {
                double value = elapsed.doubleValue;
                if (playing && [stamp isKindOfClass:NSDate.class]) value += -[stamp timeIntervalSinceNow];
                out[@"elapsed"] = @(value);
            }

            NSString *track = [NSString stringWithFormat:@"%@|%@|%@|%@", bundleID, title, out[@"artist"], out[@"album"]];
            NSString *artworkID = [info[@"kMRMediaRemoteNowPlayingInfoArtworkIdentifier"] description]
                ?: [NSString stringWithFormat:@"%lu", (unsigned long)[info[@"kMRMediaRemoteNowPlayingInfoArtworkData"] length]];
            NSData *artwork = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
            BOOL trackChanged = ![track isEqualToString:lastTrack];
            BOOL artworkChanged = artwork.length > 0 && ![artworkID isEqualToString:lastArtworkID];
            if (trackChanged) out[@"trackChanged"] = @YES;
            if (artworkChanged) out[@"artwork"] = [artwork base64EncodedStringWithOptions:0];

            NSString *key = [NSString stringWithFormat:@"%@|%d|%@|%ld", track, playing, out[@"duration"],
                             (long)([elapsed doubleValue] / 3)];
            if (trackChanged || artworkChanged || ![key isEqualToString:lastKey] || -[lastSent timeIntervalSinceNow] > 5) {
                writeLine(out);
                lastKey = key;
                lastTrack = track;
                if (artworkChanged) lastArtworkID = artworkID;
                if (trackChanged && artwork.length == 0) lastArtworkID = @"";
                lastSent = [NSDate date];
            }
        }
        usleep(500 * 1000);
    }
}

void relax_command(void) {
    MRSendCommand send = (MRSendCommand)mr("MRMediaRemoteSendCommand");
    const char *value = getenv("RELAX_COMMAND");
    if (!send || !value) return;
    send(atoi(value), NULL);
    usleep(200 * 1000);
}

typedef void (*MRSetElapsed)(double);

/// 환경 변수 RELAX_SEEK(초) 위치로 옮긴다.
void relax_seek(void) {
    MRSetElapsed setElapsed = (MRSetElapsed)mr("MRMediaRemoteSetElapsedTime");
    const char *value = getenv("RELAX_SEEK");
    if (!setElapsed || !value) return;
    setElapsed(atof(value));
    usleep(200 * 1000);
}
