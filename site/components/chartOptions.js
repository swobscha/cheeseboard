// Shared ECharts options for the charts with several series (passed to LineChart/AreaChart/BarChart).

// Hovering a line or its legend entry brings it forward, fades the others and shows its name at the line's end.
export const highlightSeries = {
	triggerLineEvent: true,
	emphasis: { focus: 'series', lineStyle: { width: 3 }, endLabel: { show: true, formatter: '{a}', fontWeight: 'bold' } },
	blur: { lineStyle: { opacity: 0.12 }, areaStyle: { opacity: 0.12 } }
};

// Stacked areas: the same, without end labels (hovering highlights every band at once, so all labels would show).
export const highlightArea = {
	emphasis: { focus: 'series' },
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

// Hover tooltip that lists the series largest first (Evidence's own lists them in reverse series order).
// fmt: 'pct' (shares stored as fractions), 'num' (counts) or 'pts' (signed percentage points).
// swap: true for horizontal bar charts (swapXY), where the value is the first coordinate.
const formats = {
	pct: (v) => (v * 100).toFixed(v < 0.01 && v > 0 ? 1 : 0) + '%',
	num: (v) => Math.round(v).toLocaleString('en-US'),
	pts: (v) => (v > 0 ? '+' : '') + v.toFixed(1)
};
export function sortedTooltip(fmt, swap = false) {
	const show = formats[fmt];
	const valueOf = (p) => (Array.isArray(p.value) ? p.value[swap ? 0 : 1] : p.value);
	return {
		tooltip: {
			formatter: (params) => {
				const rows = params
					.filter((p) => p.seriesName !== 'stackTotal' && valueOf(p) != null)
					.sort((a, b) => valueOf(b) - valueOf(a));
				// Dates are stored at midnight UTC, so format them in UTC (the local label can show the day before).
				const axis = params[0]?.axisValue;
				const title = typeof axis === 'number' ? new Date(axis).toISOString().slice(0, 10) : (axis ?? '');
				return (
					`<span style='font-weight: 600;'>${title}</span>` +
					rows
						.map(
							(p) =>
								`<br> <span style='font-size: 11px;'>${p.marker} ${p.seriesName}</span>` +
								`<span style='float: right; margin-left: 10px; font-size: 12px;'>${show(valueOf(p))}</span>`
						)
						.join('')
				);
			}
		}
	};
}

// Time charts with several series: zoom plus the sorted tooltip.
export const timeChart = (fmt) => ({ ...zoomTime, ...sortedTooltip(fmt) });
