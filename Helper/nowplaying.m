// Streams macOS "Now Playing" state as JSON lines on stdout; reads commands on stdin.
// Loaded into /usr/bin/perl because macOS only answers Apple-signed processes.
// MediaRemote is a private framework, so a macOS update may break this file.
#import <Foundation/Foundation.h>
#import <dlfcn.h>
typedef void (*GetInfo)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*GetPlaying)(dispatch_queue_t, void (^)(Boolean));
typedef void (*GetClient)(dispatch_queue_t, void (^)(id));
typedef void (*Reg)(dispatch_queue_t);
typedef Boolean (*Send)(int, CFDictionaryRef);
typedef void (*Seek)(double);
static GetInfo getInfo; static GetPlaying getPlaying; static GetClient getClient; static Send sendCmd; static Seek seek;
static NSString *lastArt = @""; static NSString *lastTrack = @""; static BOOL pending;
#define K(x) @"kMRMediaRemoteNowPlayingInfo" x
static void put(NSDictionary *d) {
  NSData *j = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil]; if (!j) return;
  fwrite(j.bytes, 1, j.length, stdout); fputc('\n', stdout); fflush(stdout);
}
static void emit(void) {
  pending = NO;
  getInfo(dispatch_get_main_queue(), ^(CFDictionaryRef raw) {
    NSDictionary *i = [(__bridge NSDictionary *)raw copy];
    getPlaying(dispatch_get_main_queue(), ^(Boolean playing) {
      getClient(dispatch_get_main_queue(), ^(id client) {
        NSString *title = i[K("Title")] ?: @"", *artist = i[K("Artist")] ?: @"";
        NSMutableDictionary *o = [@{@"title": title, @"artist": artist, @"album": i[K("Album")] ?: @"",
          @"playing": @((BOOL)playing), @"duration": i[K("Duration")] ?: @0, @"elapsed": i[K("ElapsedTime")] ?: @0,
          @"rate": i[K("PlaybackRate")] ?: @0} mutableCopy];
        NSDate *ts = i[K("Timestamp")]; if (ts) o[@"timestamp"] = @(ts.timeIntervalSince1970);
        @try { NSString *b = [client valueForKey:@"bundleIdentifier"]; if (b) o[@"bundle"] = b; } @catch (id e) {}
        NSString *track = [NSString stringWithFormat:@"%@|%@", title, artist];
        NSData *art = i[K("ArtworkData")];
        if (![track isEqual:lastTrack]) { lastTrack = track; lastArt = @""; o[@"trackChanged"] = @YES; }
        if (art.length) {
          NSString *key = [NSString stringWithFormat:@"%lu-%lu", (unsigned long)art.length, (unsigned long)art.hash];
          if (![key isEqual:lastArt]) { lastArt = key; o[@"art"] = [art base64EncodedStringWithOptions:0]; }
        }
        put(o);
      });
    });
  });
}
static void schedule(void) {
  if (pending) return; pending = YES;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 80 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ emit(); });
}
__attribute__((visibility("default"))) void np_main(void) {
  void *h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
  getInfo = dlsym(h, "MRMediaRemoteGetNowPlayingInfo"); getPlaying = dlsym(h, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
  getClient = dlsym(h, "MRMediaRemoteGetNowPlayingClient"); sendCmd = dlsym(h, "MRMediaRemoteSendCommand");
  seek = dlsym(h, "MRMediaRemoteSetElapsedTime"); Reg reg = dlsym(h, "MRMediaRemoteRegisterForNowPlayingNotifications");
  if (!getInfo || !getPlaying || !getClient || !sendCmd || !reg) { put(@{@"error": @"MediaRemote symbols missing"}); exit(2); }
  reg(dispatch_get_main_queue());
  for (NSString *n in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification", @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification", @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"])
    [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *x) { schedule(); }];
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    char line[128];
    while (fgets(line, sizeof line, stdin)) {
      NSString *s = [@(line) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
      dispatch_async(dispatch_get_main_queue(), ^{
        if ([s isEqual:@"toggle"]) sendCmd(2, NULL);
        else if ([s isEqual:@"next"]) sendCmd(4, NULL);
        else if ([s isEqual:@"prev"]) sendCmd(5, NULL);
        else if ([s hasPrefix:@"seek "] && seek) seek([[s substringFromIndex:5] doubleValue]);
        schedule();
      });
    }
    exit(0);  // app went away
  });
  schedule();
  CFRunLoopRun();
}
