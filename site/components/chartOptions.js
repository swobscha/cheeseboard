// Shared ECharts options for the time-series charts with many lines (passed to LineChart/AreaChart).

// Hovering a line or its legend entry brings it forward, fades the others and shows its name at the line's end.
export const highlightSeries = {
	triggerLineEvent: true,
	emphasis: { focus: 'series', lineStyle: { width: 3 }, endLabel: { show: true, formatter: '{a}', fontWeight: 'bold' } },
	blur: { lineStyle: { opacity: 0.12 }, areaStyle: { opacity: 0.12 } }
};

// Zoom into a time range: scroll or pinch on the chart, or drag the slider under it (drag it back out to reset).
// filterMode 'none' keeps every point, so lines run to the edges of the window instead of stopping at the last
// point inside it (or vanishing when the window holds one point). Zoom stops at 8 weeks.
const EIGHT_WEEKS_MS = 8 * 7 * 24 * 3600 * 1000;
const zoomSettings = { xAxisIndex: 0, filterMode: 'none', minValueSpan: EIGHT_WEEKS_MS };
export const zoomTime = {
	dataZoom: [
		{ type: 'inside', ...zoomSettings },
		{ type: 'slider', ...zoomSettings, height: 20, bottom: 4, labelFormatter: '' }
	],
	// The time axis ends at the latest week with data, not at a rounded date after it.
	xAxis: { min: 'dataMin', max: 'dataMax' },
	grid: { bottom: 44, right: 90 }
};
