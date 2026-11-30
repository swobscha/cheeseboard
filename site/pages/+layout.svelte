<script>
	// Evidence's default layout, plus Show Queries off by default everywhere (Evidence turns it on in dev).
	// The first visit in a browser sets it off once; after that the ⋮ menu toggle is remembered as usual.
	import '@evidence-dev/tailwind/fonts.css';
	import '../app.css';
	import { EvidenceDefaultLayout } from '@evidence-dev/core-components';
	import { showQueries } from '@evidence-dev/component-utilities/stores';
	import { browser } from '$app/environment';
	import { onMount } from 'svelte';
	import { wireChartHover } from '$lib/chartOptions.js';
	export let data;

	if (browser && localStorage.getItem('showQueriesDefaultApplied') === null) {
		showQueries.set(false);
		localStorage.setItem('showQueriesDefaultApplied', 'true');
	}

	// Evidence's <Value> ends with a space ("2026-W47 )"); the text after it brings its own space where one belongs.
	function trimValueSpaces() {
		const values = 'article :is(p, li, h1, h2, h3, strong) > span:not([class])';
		for (const span of document.querySelectorAll(values)) {
			const last = span.lastChild;
			if (last?.nodeType === Node.TEXT_NODE && last.textContent.endsWith(' ')) {
				last.textContent = last.textContent.trimEnd();
			}
		}
	}

	// Charts appear and are rebuilt as data loads and inputs change; wire hover tracking onto each new one.
	onMount(() => {
		let queued = false;
		const observer = new MutationObserver(() => {
			if (queued) return;
			queued = true;
			// A short timer rather than requestAnimationFrame, which doesn't run in background or embedded views.
			setTimeout(() => {
				queued = false;
				wireChartHover();
				trimValueSpaces();
			}, 30);
		});
		observer.observe(document.body, {
			subtree: true,
			childList: true,
			characterData: true,
			attributes: true,
			attributeFilter: ['_echarts_instance_']
		});
		wireChartHover();
		trimValueSpaces();
		return () => observer.disconnect();
	});
</script>

<EvidenceDefaultLayout {data} title="Dev Tool Tracker" homePageName="Overview" hideBreadcrumbs>
	<slot slot="content" />
</EvidenceDefaultLayout>

<style>
	/*
	 * One type scale for every page:
	 *   page title 30px bold · section heading 22px semibold · sub-heading 18px semibold · body 16px ·
	 *   controls, tables and chart titles 14px · control labels and small print 12px.
	 */
	:global(h1.title),
	:global(h1.markdown) {
		font-size: 1.875rem;
		line-height: 2.25rem;
		letter-spacing: -0.01em;
		color: var(--base-heading);
	}
	:global(h1.title:first-of-type),
	:global(h1.markdown:first-of-type) {
		margin-bottom: 0.75rem;
	}
	:global(h2.markdown) {
		font-size: 1.375rem;
		line-height: 1.75rem;
		margin-top: 3rem;
		margin-bottom: 0.75rem;
	}
	:global(h3.markdown) {
		font-size: 1.125rem;
		margin-top: 2rem;
		margin-bottom: 0.5rem;
	}

	/* Sidebar links keep the pages' own sentence-case titles (Evidence capitalizes every word). */
	:global(aside a.capitalize),
	:global(#mobileScrollable a.capitalize) {
		text-transform: none;
	}

	/* Room around charts and tables, so each reads as its own block. */
	:global(article .chart-container) {
		margin-top: 1.25rem;
		margin-bottom: 1.75rem;
	}

	/*
	 * Controls. Page-wide controls sit in one labelled bar under the intro: <div class="controls">, with each control
	 * in <div class="control"><span class="control-label">Label</span> ... </div>. Controls for one chart use
	 * <div class="controls section"> right above it. Every button and dropdown is the same size.
	 */
	:global(.controls) {
		display: flex;
		flex-wrap: wrap;
		align-items: flex-end;
		gap: 1rem 1.5rem;
		margin: 1.5rem 0 1.5rem;
		padding: 1rem 1.25rem;
		border: 1px solid var(--base-300);
		border-radius: 0.5rem;
		background: var(--base-200);
	}
	:global(.controls.section) {
		margin: 0.5rem 0 0.75rem;
		padding: 0;
		border: none;
		background: none;
	}
	:global(.control) {
		display: flex;
		flex-direction: column;
		min-width: 0;
	}
	:global(.control-label) {
		display: block;
		margin-bottom: 0.375rem;
		font-size: 0.75rem;
		line-height: 1rem;
		font-weight: 600;
		letter-spacing: 0.04em;
		text-transform: uppercase;
		color: var(--base-content-muted);
	}
	/* Evidence gives each input its own outer margins (and inline-block line spacing); inside a control the bar
	   spaces them instead, so every control is exactly as tall as its button. */
	:global(.control > div),
	:global(.control > .contents > div) {
		display: flex;
		margin: 0 !important;
	}
	/* The button group scrolls sideways on narrow screens, never down; its button row loses its 4px bottom margin. */
	:global(.control div.overflow-scroll) {
		overflow-x: auto;
		overflow-y: hidden;
	}
	:global(.control div.inline-flex.rounded-md.border.h-8) {
		margin: 0;
	}
	:global(div.inline-flex.rounded-md.border.h-8) {
		height: 2.5rem;
		background: var(--base-100);
	}
	:global(div.inline-flex.rounded-md.border.h-8 > button) {
		height: 100%;
		padding: 0 1.125rem;
		font-size: 0.875rem;
		font-weight: 500;
	}
	/* A row of headline numbers (BigValue) as its own block, so the text after it starts on a new line. */
	:global(.headline-values) {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem 1.5rem;
		margin: 1rem 0 1.25rem;
	}
	/* Placeholder for a sentence whose numbers are still loading: one grey bar per line of text, the same height as
	   the sentence, so the page doesn't jump when it arrives. Rendered by components/LoadingText.svelte. */
	:global(.loading-text) {
		margin-bottom: 1.25rem;
	}
	:global(.loading-text > span) {
		display: block;
		height: 0.75rem;
		margin: 0.4375rem 0;
		border-radius: 0.25rem;
		background: var(--base-300);
		animation: loading-pulse 1.4s ease-in-out infinite;
	}
	:global(.loading-text > span:last-child) {
		width: 55%;
	}
	/* The same for a row of headline numbers (BigValue): one block per number, the size of a loaded one. */
	:global(.loading-values > span) {
		display: block;
		width: 8.5rem;
		height: 3rem;
		margin: 0.5rem 0.75rem 0.75rem 0;
		border-radius: 0.375rem;
		background: var(--base-300);
		animation: loading-pulse 1.4s ease-in-out infinite;
	}
	@keyframes -global-loading-pulse {
		50% {
			opacity: 0.45;
		}
	}
	@media (prefers-reduced-motion: reduce) {
		:global(.loading-text > span),
		:global(.loading-values > span) {
			animation: none;
		}
	}
	/* Dropdown lists are 200px wide by default, which wraps longer labels ("structured output and prompting"). */
	:global([data-popover-content]) {
		width: min(320px, calc(100vw - 32px)) !important;
	}
	:global(button[data-popover-trigger]) {
		height: 2.5rem;
		padding: 0 0.875rem;
		font-size: 0.875rem;
		font-weight: 500;
		background: var(--base-100);
	}
</style>
