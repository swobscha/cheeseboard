// Shared ECharts options for the time-series charts with many lines (passed to LineChart/AreaChart).

// Hovering a line or its legend entry brings it forward, fades the others and shows its name at the line's end.
export const highlightSeries = {
	triggerLineEvent: true,
	emphasis: { focus: 'series', lineStyle: { width: 3 }, endLabel: { show: true, formatter: '{a}', fontWeight: 'bold' } },
	blur: { lineStyle: { opacity: 0.12 }, areaStyle: { opacity: 0.12 } }
};

// Zoom into a time range: scroll or pinch on the chart, or drag the slider under it (drag it back out to reset).
export const zoomTime = {
	dataZoom: [
		{ type: 'inside', xAxisIndex: 0 },
		{ type: 'slider', xAxisIndex: 0, height: 20, bottom: 4, labelFormatter: '' }
	],
	grid: { bottom: 44, right: 90 }
};
