// Shared ECharts options for the charts with several series (passed to LineChart/AreaChart/BarChart).
//
// Number formats used across the site:
//   counts           whole numbers in tables and text (1,234,567); compact on chart axes (1.2M, via compactAxis)
//   shares           % with one decimal (44.6%); axis ticks may drop the decimal
//   changes (YoY)    whole % (+194%); share changes in points with one decimal (+2.5)
//   growth ratios    "×", one decimal under 10 and whole above (4.7×, 2,286×)
//   statistics       correlation 2 decimals, p 4, q 3
import { getInstanceByDom } from 'echarts';

// Hovering a line or band brings it forward and fades the others; its row in the hover popup is highlighted too
// (see sortedTooltip). triggerLineEvent lets the line itself, not only its points, register the hover.
export const highlightSeries = {
	triggerLineEvent: true,
	emphasis: { focus: 'series', lineStyle: { width: 3 } },
	blur: { lineStyle: { opacity: 0.12 }, areaStyle: { opacity: 0.12 } }
};
export const highlightArea = highlightSeries;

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
	grid: { bottom: 44 }
};

// Compact numbers on the value axis (250M, not 250,000,000); the hover popup keeps the full number.
const compact = new Intl.NumberFormat('en-US', { notation: 'compact', maximumFractionDigits: 1 });
export const compactAxis = { yAxis: { axisLabel: { formatter: (v) => compact.format(v) } } };

// A log value axis for horizontal bar charts (swapXY), where Evidence's yLog has no effect; bars start at 1×.
// The axis draws no tick labels inside Evidence, so charts using it show each bar's value instead (labels=true).
export const logBars = { xAxis: { type: 'log', logBase: 10, min: 1, axisLabel: { show: false } } };

// The series under the mouse, if any (one chart is hovered at a time). Set by wireChartHover.
let hovered = null;

// Hover popup that lists the series largest first (Evidence's own lists them in reverse series order), with the
// hovered series in bold and the others faded.
// fmt: 'pct' (shares stored as fractions), 'num' (counts) or 'pts' (signed percentage points).
// swap: true for horizontal bar charts (swapXY), where the value is the first coordinate.
const formats = {
	pct: (v) => (v * 100).toFixed(1) + '%',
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
				const focus = rows.some((p) => p.seriesName === hovered) ? hovered : null;
				// Dates are stored at midnight UTC, so format them in UTC (the local label can show the day before).
				const axis = params[0]?.axisValue;
				const title = typeof axis === 'number' ? new Date(axis).toISOString().slice(0, 10) : (axis ?? '');
				return (
					`<div style='font-weight: 600;'>${title}</div>` +
					rows
						.map((p) => {
							const style = focus === null ? '' : p.seriesName === focus ? 'font-weight: 700;' : 'opacity: 0.35;';
							return (
								`<div style='${style}'><span style='font-size: 11px;'>${p.marker} ${p.seriesName}</span>` +
								`<span style='float: right; margin-left: 10px; font-size: 12px;'>${show(valueOf(p))}</span></div>`
							);
						})
						.join('')
				);
			}
		}
	};
}

// Time charts with several series: zoom plus the sorted tooltip.
export const timeChart = (fmt) => ({ ...zoomTime, ...sortedTooltip(fmt) });

// Listen for hovers on every chart on the page, so the popup knows which series the mouse is on. When that
// changes, the popup is redrawn at the mouse position (ECharts doesn't redraw it while the hovered week stays the
// same). Called from +layout.svelte whenever charts are added or rebuilt.
const wired = new WeakSet();
export function wireChartHover(root = document) {
	for (const el of root.querySelectorAll('[_echarts_instance_]')) {
		const chart = getInstanceByDom(el);
		if (!chart || wired.has(chart)) continue;
		wired.add(chart);
		const redraw = (e) => {
			const ev = e?.event;
			if (!ev) return;
			chart.dispatchAction({ type: 'hideTip' });
			chart.dispatchAction({ type: 'showTip', x: ev.offsetX, y: ev.offsetY });
		};
		chart.on('mouseover', (e) => {
			if (e.componentType === 'series' && hovered !== e.seriesName) {
				hovered = e.seriesName;
				redraw(e);
			}
		});
		chart.on('mouseout', (e) => {
			if (e.componentType === 'series') {
				hovered = null;
				redraw(e);
			}
		});
		chart.getZr().on('globalout', () => {
			hovered = null;
		});
	}
}
