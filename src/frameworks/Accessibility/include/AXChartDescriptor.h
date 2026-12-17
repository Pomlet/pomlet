// Copyright (C) 2026 Darling Developers
//
// Accessibility's audio-graph chart descriptors (macOS 12), declared from the public documentation. The
// framework's other API is Swift; this header is the Objective-C part the Swift module re-exports.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CGGeometry.h>

NS_ASSUME_NONNULL_BEGIN

// The documentation does not list the raw values; they follow the order of the documented cases.
typedef NS_ENUM(NSInteger, AXChartContentDirection) {
	AXChartContentDirectionLeftToRight = 0,
	AXChartContentDirectionRightToLeft,
	AXChartContentDirectionTopToBottom,
	AXChartContentDirectionBottomToTop,
	AXChartContentDirectionRadialClockwise,
	AXChartContentDirectionRadialCounterClockwise,
} NS_SWIFT_NAME(AXChartDescriptor.ContentDirection);

typedef NS_ENUM(NSInteger, AXNumericDataAxisDescriptorScale) {
	AXScaleTypeLinear = 0,
	AXScaleTypeLog10,
	AXScaleTypeLn,
} NS_SWIFT_NAME(AXNumericDataAxisDescriptor.ScaleType);

@protocol AXDataAxisDescriptor <NSCopying>
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSAttributedString *attributedTitle;
@end

@interface AXNumericDataAxisDescriptor : NSObject <AXDataAxisDescriptor>

@property (nonatomic, assign) AXNumericDataAxisDescriptorScale scaleType;
@property (nonatomic, assign) double lowerBound;
@property (nonatomic, assign) double upperBound;
@property (nonatomic, copy) NSString *(^valueDescriptionProvider)(double value);
@property (nonatomic, copy) NSArray<NSNumber *> *gridlinePositions NS_REFINED_FOR_SWIFT;

- (instancetype)initWithTitle:(NSString *)title lowerBound:(double)lowerBound upperBound:(double)upperBound gridlinePositions:(nullable NSArray<NSNumber *> *)gridlinePositions valueDescriptionProvider:(NSString *(^)(double value))valueDescriptionProvider NS_REFINED_FOR_SWIFT;
- (instancetype)initWithAttributedTitle:(NSAttributedString *)attributedTitle lowerBound:(double)lowerBound upperBound:(double)upperBound gridlinePositions:(nullable NSArray<NSNumber *> *)gridlinePositions valueDescriptionProvider:(NSString *(^)(double value))valueDescriptionProvider NS_REFINED_FOR_SWIFT;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

@interface AXCategoricalDataAxisDescriptor : NSObject <AXDataAxisDescriptor>

@property (nonatomic, copy) NSArray<NSString *> *categoryOrder;

- (instancetype)initWithTitle:(NSString *)title categoryOrder:(NSArray<NSString *> *)categoryOrder;
- (instancetype)initWithAttributedTitle:(NSAttributedString *)attributedTitle categoryOrder:(NSArray<NSString *> *)categoryOrder;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

@interface AXDataPointValue : NSObject <NSCopying>

@property (nonatomic, assign) double number;
@property (nonatomic, copy, nullable) NSString *category;

+ (instancetype)valueWithNumber:(double)number;
+ (instancetype)valueWithCategory:(NSString *)category;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

@interface AXDataPoint : NSObject <NSCopying>

@property (nonatomic, strong) AXDataPointValue *xValue;
@property (nonatomic, strong, nullable) AXDataPointValue *yValue;
@property (nonatomic, copy) NSArray<AXDataPointValue *> *additionalValues;
@property (nonatomic, copy, nullable) NSString *label;
@property (nonatomic, copy, nullable) NSAttributedString *attributedLabel;

- (instancetype)initWithX:(AXDataPointValue *)xValue y:(nullable AXDataPointValue *)yValue;
- (instancetype)initWithX:(AXDataPointValue *)xValue y:(nullable AXDataPointValue *)yValue additionalValues:(nullable NSArray<AXDataPointValue *> *)additionalValues;
- (instancetype)initWithX:(AXDataPointValue *)xValue y:(nullable AXDataPointValue *)yValue additionalValues:(nullable NSArray<AXDataPointValue *> *)additionalValues label:(nullable NSString *)label;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

@interface AXDataSeriesDescriptor : NSObject <NSCopying>

@property (nonatomic, copy, nullable) NSString *name;
@property (nonatomic, copy) NSAttributedString *attributedName;
@property (nonatomic, assign) BOOL isContinuous;
@property (nonatomic, copy) NSArray<AXDataPoint *> *dataPoints;

- (instancetype)initWithName:(NSString *)name isContinuous:(BOOL)isContinuous dataPoints:(NSArray<AXDataPoint *> *)dataPoints;
- (instancetype)initWithAttributedName:(NSAttributedString *)attributedName isContinuous:(BOOL)isContinuous dataPoints:(NSArray<AXDataPoint *> *)dataPoints;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

@interface AXChartDescriptor : NSObject <NSCopying>

@property (nonatomic, copy, nullable) NSString *title;
@property (nonatomic, copy, nullable) NSAttributedString *attributedTitle;
@property (nonatomic, copy, nullable) NSString *summary;
@property (nonatomic, strong) id<AXDataAxisDescriptor> xAxis;
@property (nonatomic, strong, nullable) AXNumericDataAxisDescriptor *yAxis;
@property (nonatomic, copy, nullable) NSArray<id<AXDataAxisDescriptor>> *additionalAxes;
@property (nonatomic, copy) NSArray<AXDataSeriesDescriptor *> *series;
@property (nonatomic, assign) CGRect contentFrame;
@property (nonatomic, assign) AXChartContentDirection contentDirection;

- (instancetype)initWithTitle:(nullable NSString *)title summary:(nullable NSString *)summary xAxisDescriptor:(id<AXDataAxisDescriptor>)xAxis yAxisDescriptor:(nullable AXNumericDataAxisDescriptor *)yAxis series:(NSArray<AXDataSeriesDescriptor *> *)series;
- (instancetype)initWithAttributedTitle:(nullable NSAttributedString *)attributedTitle summary:(nullable NSString *)summary xAxisDescriptor:(id<AXDataAxisDescriptor>)xAxis yAxisDescriptor:(nullable AXNumericDataAxisDescriptor *)yAxis series:(NSArray<AXDataSeriesDescriptor *> *)series;
- (instancetype)initWithTitle:(nullable NSString *)title summary:(nullable NSString *)summary xAxisDescriptor:(id<AXDataAxisDescriptor>)xAxis yAxisDescriptor:(nullable AXNumericDataAxisDescriptor *)yAxis additionalAxes:(nullable NSArray<id<AXDataAxisDescriptor>> *)additionalAxes series:(NSArray<AXDataSeriesDescriptor *> *)series;
- (instancetype)initWithAttributedTitle:(nullable NSAttributedString *)attributedTitle summary:(nullable NSString *)summary xAxisDescriptor:(id<AXDataAxisDescriptor>)xAxis yAxisDescriptor:(nullable AXNumericDataAxisDescriptor *)yAxis additionalAxes:(nullable NSArray<id<AXDataAxisDescriptor>> *)additionalAxes series:(NSArray<AXDataSeriesDescriptor *> *)series;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

@protocol AXChart <NSObject>
@property (nonatomic, strong, nullable) AXChartDescriptor *accessibilityChartDescriptor;
@end

NS_ASSUME_NONNULL_END
