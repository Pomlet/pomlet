// The Swift refinements of the chart descriptors in AXChartDescriptor.h, from the public documentation.
@_exported import _AccessibilityChartDescriptors
import Foundation

extension AXDataPoint {
    public enum Value {
        case number(Double)
        case category(String)
    }

    public convenience init(x: String, y: Double?, additionalValues: [AXDataPoint.Value], label: String?) {
        self.init(xValue: AXDataPointValue(category: x), y: y, additionalValues: additionalValues, label: label)
    }

    public convenience init(x: Double, y: Double?, additionalValues: [AXDataPoint.Value], label: String?) {
        self.init(xValue: AXDataPointValue(number: x), y: y, additionalValues: additionalValues, label: label)
    }

    private convenience init(xValue: AXDataPointValue, y: Double?, additionalValues: [AXDataPoint.Value], label: String?) {
        let values = additionalValues.map { value -> AXDataPointValue in
            switch value {
            case .number(let number): return AXDataPointValue(number: number)
            case .category(let category): return AXDataPointValue(category: category)
            }
        }
        self.init(x: xValue, y: y.map { AXDataPointValue(number: $0) }, additionalValues: values, label: label)
    }
}

extension AXNumericDataAxisDescriptor {
    public convenience init(title: String, range: ClosedRange<Double>, gridlinePositions: [Double],
                            valueDescriptionProvider: @escaping (Double) -> String) {
        self.init(__title: title, lowerBound: range.lowerBound, upperBound: range.upperBound,
                  gridlinePositions: gridlinePositions.map { NSNumber(value: $0) },
                  valueDescriptionProvider: valueDescriptionProvider)
    }

    public convenience init(attributedTitle: NSAttributedString, range: ClosedRange<Double>, gridlinePositions: [Double],
                            valueDescriptionProvider: @escaping (Double) -> String) {
        self.init(__attributedTitle: attributedTitle, lowerBound: range.lowerBound, upperBound: range.upperBound,
                  gridlinePositions: gridlinePositions.map { NSNumber(value: $0) },
                  valueDescriptionProvider: valueDescriptionProvider)
    }

    public var range: ClosedRange<Double> {
        get { lowerBound...upperBound }
        set {
            lowerBound = newValue.lowerBound
            upperBound = newValue.upperBound
        }
    }

    public var gridlinePositions: [Double] {
        get { __gridlinePositions.map { $0.doubleValue } }
        set { __gridlinePositions = newValue.map { NSNumber(value: $0) } }
    }
}

extension AXChartDescriptor {
    public convenience init(title: String?, summary: String?, xAxis: any AXDataAxisDescriptor,
                            yAxis: AXNumericDataAxisDescriptor?, additionalAxes: [any AXDataAxisDescriptor],
                            series: [AXDataSeriesDescriptor]) {
        self.init(title: title, summary: summary, xAxisDescriptor: xAxis, yAxisDescriptor: yAxis,
                  additionalAxes: additionalAxes, series: series)
    }

    public convenience init(attributedTitle: NSAttributedString?, summary: String?, xAxis: any AXDataAxisDescriptor,
                            yAxis: AXNumericDataAxisDescriptor?, additionalAxes: [any AXDataAxisDescriptor],
                            series: [AXDataSeriesDescriptor]) {
        self.init(attributedTitle: attributedTitle, summary: summary, xAxisDescriptor: xAxis, yAxisDescriptor: yAxis,
                  additionalAxes: additionalAxes, series: series)
    }
}
