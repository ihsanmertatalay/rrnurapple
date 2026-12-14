#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Oynatıcının çaldığı sesin anlık seviyesi (RMS, 0…1). Mikrofon kullanılmaz.
/// Ses iş parçacığı yazar, ana iş parçacığı okur; kilitsizdir.
@interface NRLevelMeter : NSObject

/// En son ölçülen seviye; son 250 ms içinde ölçüm yoksa 0.
- (float)currentLevel;

/// Şimdiye kadar işlenen ses arabelleği sayısı (ölçümün çalıştığını anlamak için).
- (uint64_t)processedBufferCount;

/// Dinleme noktasının ses zincirine kaç kez bağlandığı (tanılama için).
- (uint64_t)prepareCount;

- (void)reset;

@end

/// AVPlayer'ın ses çıkışına takılan dinleme noktası (MTAudioProcessingTap).
/// Gerçek zamanlı ses iş parçacığında çalıştığı için C ile yazılmıştır.
@interface NRAudioLevelTap : NSObject

/// Parçanın sesini değiştirmeden `meter`a seviye yazan bir ses karışımı döndürür.
/// `track` verilmezse karışım belirli bir parçaya bağlanmaz.
+ (nullable AVAudioMix *)audioMixForTrack:(nullable AVAssetTrack *)track
                                    meter:(NRLevelMeter *)meter NS_SWIFT_NAME(makeAudioMix(track:meter:));

@end

NS_ASSUME_NONNULL_END
