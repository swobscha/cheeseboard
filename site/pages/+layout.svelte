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

	// Charts appear and are rebuilt as data loads and inputs change; wire hover tracking onto each new one.
	onMount(() => {
		let queued = false;
		const observer = new MutationObserver(() => {
			if (queued) return;
			queued = true;
			requestAnimationFrame(() => {
				queued = false;
				wireChartHover();
			});
		});
		observer.observe(document.body, { subtree: true, childList: true, attributes: true, attributeFilter: ['_echarts_instance_'] });
		wireChartHover();
		return () => observer.disconnect();
	});
</script>

<EvidenceDefaultLayout {data}>
	<slot slot="content" />
</EvidenceDefaultLayout>

<style>
	/* Larger, easier-to-click controls on every page (Evidence's defaults are 12px text, 32px tall). */
	:global(div.inline-flex.rounded-md.border.h-8) {
		height: auto;
	}
	:global(div.inline-flex.rounded-md.border.h-8 > button) {
		font-size: 0.875rem;
		padding: 0.5rem 1rem;
	}
	:global(button[data-popover-trigger]) {
		font-size: 0.875rem;
		height: 2.5rem;
		padding: 0 1rem;
	}
	/* The page's time grain is the main control: larger still. Pages wrap it in <div class="page-grain">. */
	:global(.page-grain div.inline-flex.rounded-md.border.h-8 > button) {
		font-size: 1rem;
		padding: 0.625rem 1.5rem;
	}
	:global(.page-grain span),
	:global(.page-grain p) {
		font-size: 0.875rem;
		font-weight: 600;
	}
</style>
