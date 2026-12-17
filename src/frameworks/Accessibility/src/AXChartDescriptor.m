// Copyright (C) 2026 Darling Developers
//
// Chart descriptors only carry the description of a chart to assistive technologies. A plain title and its
// attributed form stay in sync: setting either replaces both.
#import "../include/AXChartDescriptor.h"

static NSAttributedString *attributedFromPlain(NSString *string)
{
	return string ? [[NSAttributedString alloc] initWithString:string] : nil;
}

@implementation AXNumericDataAxisDescriptor
{
	NSAttributedString *_attributedTitle;
}

- (instancetype)initWithTitle:(NSString *)title lowerBound:(double)lowerBound upperBound:(double)upperBound gridlinePositions:(NSArray<NSNumber *> *)gridlinePositions valueDescriptionProvider:(NSString *(^)(double))valueDescriptionProvider
{
	return [self initWithAttributedTitle:attributedFromPlain(title) lowerBound:lowerBound upperBound:upperBound gridlinePositions:gridlinePositions valueDescriptionProvider:valueDescriptionProvider];
}

- (instancetype)initWithAttributedTitle:(NSAttributedString *)attributedTitle lowerBound:(double)lowerBound upperBound:(double)upperBound gridlinePositions:(NSArray<NSNumber *> *)gridlinePositions valueDescriptionProvider:(NSString *(^)(double))valueDescriptionProvider
{
	self = [super init];
	if (self) {
		_attributedTitle = [attributedTitle copy];
		_lowerBound = lowerBound;
		_upperBound = upperBound;
		_gridlinePositions = [gridlinePositions copy] ?: @[];
		_valueDescriptionProvider = [valueDescriptionProvider copy];
	}
	return self;
}

- (NSString *)title
{
	return _attributedTitle.string ?: @"";
}

- (void)setTitle:(NSString *)title
{
	_attributedTitle = attributedFromPlain(title);
}

- (NSAttributedString *)attributedTitle
{
	return _attributedTitle ?: [[NSAttributedString alloc] init];
}

- (void)setAttributedTitle:(NSAttributedString *)attributedTitle
{
	_attributedTitle = [attributedTitle copy];
}

- (id)copyWithZone:(NSZone *)zone
{
	AXNumericDataAxisDescriptor *copy = [[AXNumericDataAxisDescriptor alloc] initWithAttributedTitle:_attributedTitle lowerBound:_lowerBound upperBound:_upperBound gridlinePositions:_gridlinePositions valueDescriptionProvider:_valueDescriptionProvider];
	copy.scaleType = _scaleType;
	return copy;
}

@end

@implementation AXCategoricalDataAxisDescriptor
{
	NSAttributedString *_attributedTitle;
}

- (instancetype)initWithTitle:(NSString *)title categoryOrder:(NSArray<NSString *> *)categoryOrder
{
	return [self initWithAttributedTitle:attributedFromPlain(title) categoryOrder:categoryOrder];
}

- (instancetype)initWithAttributedTitle:(NSAttributedString *)attributedTitle categoryOrder:(NSArray<NSString *> *)categoryOrder
{
	self = [super init];
	if (self) {
		_attributedTitle = [attributedTitle copy];
		_categoryOrder = [categoryOrder copy] ?: @[];
	}
	return self;
}

- (NSString *)title
{
	return _attributedTitle.string ?: @"";
}

- (void)setTitle:(NSString *)title
{
	_attributedTitle = attributedFromPlain(title);
}

- (NSAttributedString *)attributedTitle
{
	return _attributedTitle ?: [[NSAttributedString alloc] init];
}

- (void)setAttributedTitle:(NSAttributedString *)attributedTitle
{
	_attributedTitle = [attributedTitle copy];
}

- (id)copyWithZone:(NSZone *)zone
{
	return [[AXCategoricalDataAxisDescriptor alloc] initWithAttributedTitle:_attributedTitle categoryOrder:_categoryOrder];
}

@end

@interface AXDataPointValue ()
- (instancetype)initPrivate;
@end

@implementation AXDataPointValue

+ (instancetype)valueWithNumber:(double)number
{
	AXDataPointValue *value = [[self alloc] initPrivate];
	value.number = number;
	return value;
}

+ (instancetype)valueWithCategory:(NSString *)category
{
	AXDataPointValue *value = [[self alloc] initPrivate];
	value.category = category;
	return value;
}

- (instancetype)initPrivate
{
	return [super init];
}

- (id)copyWithZone:(NSZone *)zone
{
	AXDataPointValue *copy = [[AXDataPointValue alloc] initPrivate];
	copy.number = _number;
	copy.category = _category;
	return copy;
}

@end

@implementation AXDataPoint

- (instancetype)initWithX:(AXDataPointValue *)xValue y:(AXDataPointValue *)yValue
{
	return [self initWithX:xValue y:yValue additionalValues:nil label:nil];
}

- (instancetype)initWithX:(AXDataPointValue *)xValue y:(AXDataPointValue *)yValue additionalValues:(NSArray<AXDataPointValue *> *)additionalValues
{
	return [self initWithX:xValue y:yValue additionalValues:additionalValues label:nil];
}

- (instancetype)initWithX:(AXDataPointValue *)xValue y:(AXDataPointValue *)yValue additionalValues:(NSArray<AXDataPointValue *> *)additionalValues label:(NSString *)label
{
	self = [super init];
	if (self) {
		_xValue = xValue;
		_yValue = yValue;
		_additionalValues = [additionalValues copy] ?: @[];
		_attributedLabel = attributedFromPlain(label);
	}
	return self;
}

- (NSString *)label
{
	return _attributedLabel.string;
}

- (void)setLabel:(NSString *)label
{
	_attributedLabel = attributedFromPlain(label);
}

- (id)copyWithZone:(NSZone *)zone
{
	AXDataPoint *copy = [[AXDataPoint alloc] initWithX:_xValue y:_yValue additionalValues:_additionalValues];
	copy.attributedLabel = _attributedLabel;
	return copy;
}

@end

@implementation AXDataSeriesDescriptor

- (instancetype)initWithName:(NSString *)name isContinuous:(BOOL)isContinuous dataPoints:(NSArray<AXDataPoint *> *)dataPoints
{
	return [self initWithAttributedName:attributedFromPlain(name) isContinuous:isContinuous dataPoints:dataPoints];
}

- (instancetype)initWithAttributedName:(NSAttributedString *)attributedName isContinuous:(BOOL)isContinuous dataPoints:(NSArray<AXDataPoint *> *)dataPoints
{
	self = [super init];
	if (self) {
		_attributedName = [attributedName copy];
		_isContinuous = isContinuous;
		_dataPoints = [dataPoints copy] ?: @[];
	}
	return self;
}

- (NSString *)name
{
	return _attributedName.string;
}

- (void)setName:(NSString *)name
{
	_attributedName = attributedFromPlain(name);
}

- (NSAttributedString *)attributedName
{
	return _attributedName ?: [[NSAttributedString alloc] init];
}

- (id)copyWithZone:(NSZone *)zone
{
	return [[AXDataSeriesDescriptor alloc] initWithAttributedName:_attributedName isContinuous:_isContinuous dataPoints:_dataPoints];
}

@end

@implementation AXChartDescriptor

- (instancetype)initWithTitle:(NSString *)title summary:(NSString *)summary xAxisDescriptor:(id<AXDataAxisDescriptor>)xAxis yAxisDescriptor:(AXNumericDataAxisDescriptor *)yAxis series:(NSArray<AXDataSeriesDescriptor *> *)series
{
	return [self initWithAttributedTitle:attributedFromPlain(title) summary:summary xAxisDescriptor:xAxis yAxisDescriptor:yAxis additionalAxes:nil series:series];
}

- (instancetype)initWithAttributedTitle:(NSAttributedString *)attributedTitle summary:(NSString *)summary xAxisDescriptor:(id<AXDataAxisDescriptor>)xAxis yAxisDescriptor:(AXNumericDataAxisDescriptor *)yAxis series:(NSArray<AXDataSeriesDescriptor *> *)series
{
	return [self initWithAttributedTitle:attributedTitle summary:summary xAxisDescriptor:xAxis yAxisDescriptor:yAxis additionalAxes:nil series:series];
}

- (instancetype)initWithTitle:(NSString *)title summary:(NSString *)summary xAxisDescriptor:(id<AXDataAxisDescriptor>)xAxis yAxisDescriptor:(AXNumericDataAxisDescriptor *)yAxis additionalAxes:(NSArray<id<AXDataAxisDescriptor>> *)additionalAxes series:(NSArray<AXDataSeriesDescriptor *> *)series
{
	return [self initWithAttributedTitle:attributedFromPlain(title) summary:summary xAxisDescriptor:xAxis yAxisDescriptor:yAxis additionalAxes:additionalAxes series:series];
}

- (instancetype)initWithAttributedTitle:(NSAttributedString *)attributedTitle summary:(NSString *)summary xAxisDescriptor:(id<AXDataAxisDescriptor>)xAxis yAxisDescriptor:(AXNumericDataAxisDescriptor *)yAxis additionalAxes:(NSArray<id<AXDataAxisDescriptor>> *)additionalAxes series:(NSArray<AXDataSeriesDescriptor *> *)series
{
	self = [super init];
	if (self) {
		_attributedTitle = [attributedTitle copy];
		_summary = [summary copy];
		_xAxis = xAxis;
		_yAxis = yAxis;
		_additionalAxes = [additionalAxes copy];
		_series = [series copy] ?: @[];
	}
	return self;
}

- (NSString *)title
{
	return _attributedTitle.string;
}

- (void)setTitle:(NSString *)title
{
	_attributedTitle = attributedFromPlain(title);
}

- (id)copyWithZone:(NSZone *)zone
{
	AXChartDescriptor *copy = [[AXChartDescriptor alloc] initWithAttributedTitle:_attributedTitle summary:_summary xAxisDescriptor:_xAxis yAxisDescriptor:_yAxis additionalAxes:_additionalAxes series:_series];
	copy.contentFrame = _contentFrame;
	copy.contentDirection = _contentDirection;
	return copy;
}

@end
