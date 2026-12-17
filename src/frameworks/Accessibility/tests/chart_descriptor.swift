// Accessibility's chart descriptors and their Swift initializers, and the punctuation speech attribute.
import Accessibility
import Foundation

var failures = 0
func check(_ condition: Bool, _ label: String) {
    print(condition ? "ok:" : "FAIL:", label)
    if !condition { failures += 1 }
}

let point = AXDataPoint(x: "Mon", y: 3, additionalValues: [.number(1), .category("a")], label: "first")
check(point.xValue.category == "Mon", "string x is a category value")
check(point.yValue?.number == 3, "y is a number value")
check(point.additionalValues.count == 2 && point.additionalValues[1].category == "a", "additional values convert")
check(point.label == "first" && point.attributedLabel?.string == "first", "label and attributed label agree")
check(AXDataPoint(x: 2.5, y: nil, additionalValues: [], label: nil).yValue == nil, "nil y stays nil")

let yAxis = AXNumericDataAxisDescriptor(title: "Count", range: 0...10, gridlinePositions: [0, 5, 10]) { "\($0) items" }
check(yAxis.range == 0...10 && yAxis.lowerBound == 0 && yAxis.upperBound == 10, "range sets the bounds")
check(yAxis.gridlinePositions == [0, 5, 10], "gridline positions round-trip")
check(yAxis.valueDescriptionProvider(4) == "4.0 items", "value description provider is kept")
check(yAxis.title == "Count" && yAxis.attributedTitle.string == "Count", "axis title and attributed title agree")
yAxis.title = "Total"
check(yAxis.attributedTitle.string == "Total", "setting the title replaces the attributed title")

let xAxis = AXCategoricalDataAxisDescriptor(title: "Day", categoryOrder: ["Mon", "Tue"])
let series = AXDataSeriesDescriptor(name: "Week", isContinuous: false, dataPoints: [point])
let chart = AXChartDescriptor(title: "Load", summary: "Per day", xAxis: xAxis, yAxis: yAxis, additionalAxes: [],
                              series: [series])
check(chart.title == "Load" && chart.summary == "Per day", "chart title and summary")
check((chart.xAxis as? AXCategoricalDataAxisDescriptor)?.categoryOrder == ["Mon", "Tue"], "x axis is kept")
check(chart.yAxis === yAxis && chart.series.first?.dataPoints.count == 1, "y axis and series are kept")
check((chart.copy() as? AXChartDescriptor)?.title == "Load", "copy keeps the title")

var text = AttributedString("a, b")
text.accessibilitySpeechIncludesPunctuation = true
check(text.accessibilitySpeechIncludesPunctuation == true, "punctuation attribute is stored")
check(AttributeScopes.AccessibilityAttributes.IncludesPunctuationAttribute.self is any AttributedStringKey.Type,
      "punctuation attribute is an attributed string key")

exit(failures == 0 ? 0 : 1)
