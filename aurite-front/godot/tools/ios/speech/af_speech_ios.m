// Aurite Front voice orders, iOS side: Apple's own speech recognizer, on the device only
// (requiresOnDeviceRecognition), so nothing is sent to a server and nothing costs per order.
// Same little protocol as tools/android/Speech.java, through af_speech.c:
//   available -> "1"/"0"   start "lang\nbias..." -> "ok"/"perm"/"denied"/"busy"   stop   cancel
//   state -> idle/listening/done/error:<code>   partial -> live words   results -> n-best, one per line
#import <Foundation/Foundation.h>
#import <Speech/Speech.h>
#import <AVFoundation/AVFoundation.h>

static SFSpeechRecognizer *rec;
static SFSpeechAudioBufferRecognitionRequest *req;
static SFSpeechRecognitionTask *task;
static AVAudioEngine *eng;
static NSString *st = @"idle", *part = @"", *res = @"";
static NSString *oldCat; static AVAudioSessionCategoryOptions oldOpts;
static char out[16384];
static volatile float lvl;   // mic level 0..1 while listening

static void set_state(NSString *s) { @synchronized([NSObject class]) { st = s; } }

static const char *give(NSString *s) {
	@synchronized([NSObject class]) {
		strlcpy(out, s ? s.UTF8String : "", sizeof out);
	}
	return out;
}

static SFSpeechRecognizer *recognizer(NSString *lang) {
	if (rec == nil || ![rec.locale.localeIdentifier isEqualToString:[lang stringByReplacingOccurrencesOfString:@"-" withString:@"_"]])
		rec = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:lang]];
	return rec;
}

static BOOL on_device(SFSpeechRecognizer *r) {
	if (@available(iOS 13.0, *)) return r != nil && r.supportsOnDeviceRecognition;
	return NO;
}

static void teardown(void) {
	if (eng != nil) {
		[eng.inputNode removeTapOnBus:0];
		[eng stop];
		eng = nil;
	}
	AVAudioSession *s = [AVAudioSession sharedInstance];
	if (oldCat != nil) { [s setCategory:oldCat withOptions:oldOpts error:nil]; oldCat = nil; }
}

static NSString *begin(NSString *lang, NSArray<NSString *> *bias) {
	SFSpeechRecognizer *r = recognizer(lang);
	if (!on_device(r)) return @"denied";
	SFSpeechRecognizerAuthorizationStatus a = [SFSpeechRecognizer authorizationStatus];
	AVAudioSessionRecordPermission m = [[AVAudioSession sharedInstance] recordPermission];
	if (a == SFSpeechRecognizerAuthorizationStatusNotDetermined || m == AVAudioSessionRecordPermissionUndetermined) {
		// First use: iOS shows its two prompts; the player holds TALK again afterwards.
		[SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus s) {
			(void)s;
			dispatch_async(dispatch_get_main_queue(), ^{ [[AVAudioSession sharedInstance] requestRecordPermission:^(BOOL g) { (void)g; }]; });
		}];
		return @"perm";
	}
	if (a != SFSpeechRecognizerAuthorizationStatusAuthorized || m != AVAudioSessionRecordPermissionGranted) return @"denied";
	if (task != nil) { [task cancel]; task = nil; }
	teardown();

	AVAudioSession *s = [AVAudioSession sharedInstance];
	oldCat = s.category; oldOpts = s.categoryOptions;
	NSError *e = nil;
	[s setCategory:AVAudioSessionCategoryPlayAndRecord
	   withOptions:AVAudioSessionCategoryOptionMixWithOthers | AVAudioSessionCategoryOptionDefaultToSpeaker | AVAudioSessionCategoryOptionAllowBluetooth
	         error:&e];
	[s setActive:YES error:&e];

	req = [[SFSpeechAudioBufferRecognitionRequest alloc] init];
	req.shouldReportPartialResults = YES;
	req.requiresOnDeviceRecognition = YES;
	req.taskHint = SFSpeechRecognitionTaskHintSearch;
	req.contextualStrings = bias;
	if (@available(iOS 16.0, *)) req.addsPunctuation = NO;

	eng = [[AVAudioEngine alloc] init];
	AVAudioInputNode *in = eng.inputNode;
	AVAudioFormat *f = [in outputFormatForBus:0];
	SFSpeechAudioBufferRecognitionRequest *rq = req;
	[in installTapOnBus:0 bufferSize:1024 format:f block:^(AVAudioPCMBuffer *b, AVAudioTime *t) {
		(void)t; [rq appendAudioPCMBuffer:b];
		if (b.floatChannelData != NULL && b.frameLength > 0) {
			float sum = 0; const float *d = b.floatChannelData[0];
			for (AVAudioFrameCount i = 0; i < b.frameLength; i++) sum += d[i] * d[i];
			lvl = fminf(1.0f, sqrtf(sum / b.frameLength) * 12.0f);
		}
	}];
	[eng prepare];
	if (![eng startAndReturnError:&e]) { teardown(); return [NSString stringWithFormat:@"error:%ld", (long)e.code]; }

	@synchronized([NSObject class]) { st = @"listening"; part = @""; res = @""; }
	task = [r recognitionTaskWithRequest:req resultHandler:^(SFSpeechRecognitionResult *result, NSError *err) {
		if (result != nil) {
			@synchronized([NSObject class]) { part = result.bestTranscription.formattedString; }
			if (result.isFinal) {
				NSMutableArray *all = [NSMutableArray array];
				for (SFTranscription *tr in result.transcriptions) {
					if (all.count >= 5) break;
					[all addObject:[tr.formattedString stringByReplacingOccurrencesOfString:@"\n" withString:@" "]];
				}
				@synchronized([NSObject class]) { res = [all componentsJoinedByString:@"\n"]; st = @"done"; }
			}
		}
		if (err != nil && result == nil) set_state([NSString stringWithFormat:@"error:%ld", (long)err.code]);
		if (err != nil || (result != nil && result.isFinal)) dispatch_async(dispatch_get_main_queue(), ^{ teardown(); });
	}];
	return @"ok";
}

const char *af_speech_cmd(const char *op_c, const char *arg_c) {
	NSString *op = [NSString stringWithUTF8String:op_c];
	NSString *arg = [NSString stringWithUTF8String:arg_c];
	if ([op isEqualToString:@"state"]) { @synchronized([NSObject class]) { return give(st); } }
	if ([op isEqualToString:@"partial"]) { @synchronized([NSObject class]) { return give(part); } }
	if ([op isEqualToString:@"results"]) { @synchronized([NSObject class]) { return give(res); } }
	if ([op isEqualToString:@"level"]) return give([NSString stringWithFormat:@"%.2f", lvl]);
	if ([op isEqualToString:@"available"]) return give(on_device(recognizer(arg.length ? arg : @"en-US")) ? @"1" : @"0");
	__block NSString *r = @"";
	void (^work)(void) = ^{
		if ([op isEqualToString:@"start"]) {
			NSArray *lines = [arg componentsSeparatedByString:@"\n"];
			NSString *lang = lines.count ? lines[0] : @"en-US";
			NSArray *bias = lines.count > 1 ? [lines subarrayWithRange:NSMakeRange(1, MIN(lines.count - 1, (NSUInteger)100))] : @[];
			r = begin(lang.length ? lang : @"en-US", bias);
		} else if ([op isEqualToString:@"stop"]) {
			if (eng != nil) { [eng.inputNode removeTapOnBus:0]; [eng stop]; }
			[req endAudio]; // the final words arrive in the handler: state becomes done
		} else if ([op isEqualToString:@"cancel"]) {
			[task cancel]; task = nil; req = nil; teardown(); set_state(@"idle");
		}
	};
	if ([NSThread isMainThread]) work(); else dispatch_sync(dispatch_get_main_queue(), work);
	return give(r);
}
