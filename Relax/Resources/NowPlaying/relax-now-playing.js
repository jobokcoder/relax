// Relax: 맥 전체 '지금 재생 중' 정보를 읽어 한 줄짜리 JSON 으로 계속 내보낸다.
// macOS 15.4 부터 일반 앱은 MediaRemote 를 못 읽어서, 애플이 서명한 osascript 로 실행한다.
//   읽기:  osascript -l JavaScript relax-now-playing.js stream <부모 pid>
//   명령:  osascript -l JavaScript relax-now-playing.js command <번호>   (0 재생, 1 멈춤, 2 토글, 4 다음, 5 이전)
ObjC.import('Foundation');
ObjC.import('AppKit');

const bundle = $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/');
bundle.load;

function val(v) {
  try {
    if (v === undefined || v === null || v.isNil()) return null;
    const u = ObjC.unwrap(v);
    return u === undefined ? null : u;
  } catch (e) {
    return null;
  }
}

function write(text) {
  const data = $(text + '\n').dataUsingEncoding($.NSUTF8StringEncoding);
  $.NSFileHandle.fileHandleWithStandardOutput.writeData(data);
}

function artworkBase64(item, info) {
  try {
    const art = item.artwork;
    if (art && !art.isNil()) {
      const data = art.imageData;
      if (data && !data.isNil() && data.length > 0) return data.base64EncodedStringWithOptions(0).js;
    }
  } catch (e) {}
  try {
    const data = info.valueForKey('kMRMediaRemoteNowPlayingInfoArtworkData');
    if (data && !data.isNil() && data.length > 0) return data.base64EncodedStringWithOptions(0).js;
  } catch (e) {}
  return null;
}

function snapshot(R) {
  const out = { playing: false };
  try { out.playing = !!R.localIsPlaying; } catch (e) {}
  try {
    const client = R.localNowPlayingPlayerPath.client;
    out.bundle = val(client.bundleIdentifier);
    out.app = val(client.displayName);
  } catch (e) {}
  let item = null;
  try { item = R.localNowPlayingItem; } catch (e) {}
  if (!item || item.isNil()) return { out, item: null, info: null };
  const info = item.nowPlayingInfo;
  if (info && !info.isNil()) {
    out.title = val(info.valueForKey('kMRMediaRemoteNowPlayingInfoTitle'));
    out.artist = val(info.valueForKey('kMRMediaRemoteNowPlayingInfoArtist'));
    out.album = val(info.valueForKey('kMRMediaRemoteNowPlayingInfoAlbum'));
    out.duration = val(info.valueForKey('kMRMediaRemoteNowPlayingInfoDuration'));
    out.elapsed = val(info.valueForKey('kMRMediaRemoteNowPlayingInfoElapsedTime'));
    out.rate = val(info.valueForKey('kMRMediaRemoteNowPlayingInfoPlaybackRate'));
  }
  try {
    const position = item.metadata.calculatedPlaybackPosition;
    if (typeof position === 'number' && !isNaN(position)) out.elapsed = position;
  } catch (e) {}
  return { out, item, info };
}

function stream(parentPid) {
  const R = $.NSClassFromString('MRNowPlayingRequest');
  let lastKey = '';
  let lastTrack = '';
  let lastSent = 0;
  while (true) {
    // 앱이 꺼지면 같이 끝난다.
    if (parentPid > 0) {
      const parent = $.NSRunningApplication.runningApplicationWithProcessIdentifier(parentPid);
      if (!parent || parent.isNil()) return;
    }
    const { out, item, info } = snapshot(R);
    const track = [out.bundle, out.title, out.artist, out.album].join('|');
    // 재생 위치는 매번 바뀌므로 비교에서 빼고, 5초마다 한 번은 다시 보낸다.
    const key = JSON.stringify([track, out.playing, out.duration, Math.round((out.elapsed || 0) / 3)]);
    const now = Date.now();
    if (key !== lastKey || now - lastSent > 5000) {
      if (track !== lastTrack) {
        out.artwork = item ? artworkBase64(item, info) : null;
        out.trackChanged = true;
        lastTrack = track;
      }
      write(JSON.stringify(out));
      lastKey = key;
      lastSent = now;
    }
    $.NSThread.sleepForTimeInterval(0.5);
  }
}

function command(number) {
  const controller = $.NSClassFromString('MRNowPlayingController').localRouteController;
  controller.sendCommandOptionsCompletion(number, $.NSDictionary.alloc.init, null);
  $.NSThread.sleepForTimeInterval(0.2);
}

function run(argv) {
  const mode = argv[0] || 'once';
  if (mode === 'stream') return stream(parseInt(argv[1] || '0', 10));
  if (mode === 'command') return command(parseInt(argv[1] || '2', 10));
  const { out } = snapshot($.NSClassFromString('MRNowPlayingRequest'));
  return JSON.stringify(out);
}
