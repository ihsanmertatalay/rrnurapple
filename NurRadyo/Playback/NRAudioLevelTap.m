#import "NRAudioLevelTap.h"

#import <AVFoundation/AVFoundation.h>
#import <MediaToolbox/MediaToolbox.h>
#import <math.h>
#import <stdatomic.h>
#import <stdlib.h>
#import <time.h>

typedef struct {
    _Atomic(float) level;
    _Atomic(uint64_t) updatedAtNs;
    _Atomic(uint64_t) bufferCount;
    _Atomic(uint64_t) prepareCount;
} NRLevelStorage;

static const uint64_t NRLevelStaleNs = 250ull * 1000ull * 1000ull;

static uint64_t NRNowNs(void) {
    return clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
}

@interface NRLevelMeter ()
- (NRLevelStorage *)storage;
@end

@implementation NRLevelMeter {
    NRLevelStorage *_storage;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _storage = calloc(1, sizeof(NRLevelStorage));
    }
    return self;
}

- (void)dealloc {
    free(_storage);
}

- (NRLevelStorage *)storage {
    return _storage;
}

- (float)currentLevel {
    if (_storage == NULL) { return 0; }
    uint64_t updatedAt = atomic_load_explicit(&_storage->updatedAtNs, memory_order_relaxed);
    uint64_t now = NRNowNs();
    if (updatedAt == 0 || now < updatedAt || now - updatedAt > NRLevelStaleNs) { return 0; }
    return atomic_load_explicit(&_storage->level, memory_order_relaxed);
}

- (uint64_t)processedBufferCount {
    if (_storage == NULL) { return 0; }
    return atomic_load_explicit(&_storage->bufferCount, memory_order_relaxed);
}

- (uint64_t)prepareCount {
    if (_storage == NULL) { return 0; }
    return atomic_load_explicit(&_storage->prepareCount, memory_order_relaxed);
}

- (void)reset {
    if (_storage == NULL) { return; }
    atomic_store_explicit(&_storage->level, 0, memory_order_relaxed);
    atomic_store_explicit(&_storage->updatedAtNs, 0, memory_order_relaxed);
    atomic_store_explicit(&_storage->bufferCount, 0, memory_order_relaxed);
    atomic_store_explicit(&_storage->prepareCount, 0, memory_order_relaxed);
}

@end

// MARK: - Dinleme noktası

typedef struct {
    /// Sahipliği tutulan NRLevelMeter (ölçer, dinleme noktası yaşadıkça yaşar).
    CFTypeRef meter;
    NRLevelStorage *storage;
    AudioStreamBasicDescription format;
    bool prepared;
} NRTapContext;

static void NRTapInit(MTAudioProcessingTapRef tap, void *clientInfo, void **tapStorageOut) {
    *tapStorageOut = clientInfo;
}

static void NRTapFinalize(MTAudioProcessingTapRef tap) {
    NRTapContext *context = (NRTapContext *)MTAudioProcessingTapGetStorage(tap);
    if (context == NULL) { return; }
    if (context->meter != NULL) { CFRelease(context->meter); }
    free(context);
}

static void NRTapPrepare(MTAudioProcessingTapRef tap, CMItemCount maxFrames, const AudioStreamBasicDescription *processingFormat) {
    NRTapContext *context = (NRTapContext *)MTAudioProcessingTapGetStorage(tap);
    if (context == NULL || processingFormat == NULL) { return; }
    context->format = *processingFormat;
    context->prepared = true;
    if (context->storage != NULL) {
        atomic_fetch_add_explicit(&context->storage->prepareCount, 1, memory_order_relaxed);
    }
}

static void NRTapUnprepare(MTAudioProcessingTapRef tap) {
    NRTapContext *context = (NRTapContext *)MTAudioProcessingTapGetStorage(tap);
    if (context == NULL) { return; }
    context->prepared = false;
}

static void NRTapProcess(MTAudioProcessingTapRef tap,
                         CMItemCount numberFrames,
                         MTAudioProcessingTapFlags flags,
                         AudioBufferList *bufferListInOut,
                         CMItemCount *numberFramesOut,
                         MTAudioProcessingTapFlags *flagsOut) {
    // Ses değiştirilmeden geçirilir
    OSStatus status = MTAudioProcessingTapGetSourceAudio(tap, numberFrames, bufferListInOut, flagsOut, NULL, numberFramesOut);
    if (status != noErr) { return; }

    NRTapContext *context = (NRTapContext *)MTAudioProcessingTapGetStorage(tap);
    if (context == NULL || !context->prepared || context->storage == NULL || bufferListInOut == NULL) { return; }

    const AudioFormatFlags formatFlags = context->format.mFormatFlags;
    const UInt32 bits = context->format.mBitsPerChannel;
    const bool isFloat = (formatFlags & kAudioFormatFlagIsFloat) != 0;
    const bool isSignedInt = (formatFlags & kAudioFormatFlagIsSignedInteger) != 0;
    const bool isBigEndian = (formatFlags & kAudioFormatFlagIsBigEndian) != 0;
    if (context->format.mFormatID != kAudioFormatLinearPCM || isBigEndian) { return; }

    double sum = 0;
    uint64_t count = 0;
    for (UInt32 index = 0; index < bufferListInOut->mNumberBuffers; index++) {
        const AudioBuffer buffer = bufferListInOut->mBuffers[index];
        if (buffer.mData == NULL || buffer.mDataByteSize == 0) { continue; }
        if (isFloat && bits == 32) {
            const float *samples = (const float *)buffer.mData;
            const UInt32 total = buffer.mDataByteSize / sizeof(float);
            for (UInt32 i = 0; i < total; i++) {
                const double value = samples[i];
                sum += value * value;
            }
            count += total;
        } else if (isSignedInt && bits == 16) {
            const int16_t *samples = (const int16_t *)buffer.mData;
            const UInt32 total = buffer.mDataByteSize / sizeof(int16_t);
            for (UInt32 i = 0; i < total; i++) {
                const double value = samples[i] / 32768.0;
                sum += value * value;
            }
            count += total;
        } else if (isSignedInt && bits == 32) {
            const int32_t *samples = (const int32_t *)buffer.mData;
            const UInt32 total = buffer.mDataByteSize / sizeof(int32_t);
            for (UInt32 i = 0; i < total; i++) {
                const double value = samples[i] / 2147483648.0;
                sum += value * value;
            }
            count += total;
        }
    }
    if (count == 0) { return; }

    double rms = sqrt(sum / (double)count);
    if (!isfinite(rms)) { rms = 0; }
    if (rms > 1) { rms = 1; }
    atomic_store_explicit(&context->storage->level, (float)rms, memory_order_relaxed);
    atomic_store_explicit(&context->storage->updatedAtNs, NRNowNs(), memory_order_relaxed);
    atomic_fetch_add_explicit(&context->storage->bufferCount, 1, memory_order_relaxed);
}

@implementation NRAudioLevelTap

+ (nullable AVAudioMix *)audioMixForTrack:(nullable AVAssetTrack *)track meter:(NRLevelMeter *)meter {
    NRTapContext *context = calloc(1, sizeof(NRTapContext));
    if (context == NULL) { return nil; }
    context->meter = CFBridgingRetain(meter);
    context->storage = [meter storage];

    MTAudioProcessingTapCallbacks callbacks;
    callbacks.version = kMTAudioProcessingTapCallbacksVersion_0;
    callbacks.clientInfo = context;
    callbacks.init = NRTapInit;
    callbacks.finalize = NRTapFinalize;
    callbacks.prepare = NRTapPrepare;
    callbacks.unprepare = NRTapUnprepare;
    callbacks.process = NRTapProcess;

    MTAudioProcessingTapRef tap = NULL;
    OSStatus status = MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks,
                                                 kMTAudioProcessingTapCreationFlag_PostEffects, &tap);
    if (status != noErr || tap == NULL) {
        // Dinleme noktası oluşmadıysa "finalize" çağrılmaz: belleği burada bırak
        if (context->meter != NULL) { CFRelease(context->meter); }
        free(context);
        return nil;
    }

    AVMutableAudioMixInputParameters *parameters = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    parameters.audioTapProcessor = tap;
    CFRelease(tap);

    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = @[parameters];
    return mix;
}

@end
