#import <Foundation/Foundation.h>

typedef NSString *AVMetadataKey;
typedef NSString *AVMetadataKeySpace;

extern const AVMetadataKeySpace AVMetadataKeySpaceCommon;

extern const AVMetadataKey AVMetadataCommonKeyAlbumName;
extern const AVMetadataKey AVMetadataCommonKeyArtist;
extern const AVMetadataKey AVMetadataCommonKeyArtwork;
extern const AVMetadataKey AVMetadataCommonKeyDescription;
extern const AVMetadataKey AVMetadataCommonKeyTitle;

extern const AVMetadataKey AVMetadataID3MetadataKeyUserURL;

typedef NSString *AVMediaType;
typedef NSString *AVFileType;
typedef NSString *AVMediaCharacteristic;

extern const AVMediaType AVMediaTypeAudio;
extern const AVMediaType AVMediaTypeClosedCaption;
extern const AVMediaType AVMediaTypeMuxed;
extern const AVMediaType AVMediaTypeSubtitle;
extern const AVMediaType AVMediaTypeVideo;

extern const AVMediaCharacteristic AVMediaCharacteristicAudible;
extern const AVMediaCharacteristic AVMediaCharacteristicContainsOnlyForcedSubtitles;
extern const AVMediaCharacteristic AVMediaCharacteristicLegible;

extern const AVFileType AVFileTypeMPEG4;
extern const AVFileType AVFileTypeAIFF;
extern const AVFileType AVFileTypeWAVE;
extern const AVFileType AVFileTypeQuickTimeMovie;
extern AVFileType const AVFileTypeAppleM4A;
