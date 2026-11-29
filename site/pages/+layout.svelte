<script>
	// Evidence's default layout, plus Show Queries off by default everywhere (Evidence turns it on in dev).
	// The first visit in a browser sets it off once; after that the ⋮ menu toggle is remembered as usual.
	import '@evidence-dev/tailwind/fonts.css';
	import '../app.css';
	import { EvidenceDefaultLayout } from '@evidence-dev/core-components';
	import { showQueries } from '@evidence-dev/component-utilities/stores';
	import { browser } from '$app/environment';
	export let data;

	if (browser && localStorage.getItem('showQueriesDefaultApplied') === null) {
		showQueries.set(false);
		localStorage.setItem('showQueriesDefaultApplied', 'true');
	}
</script>

<EvidenceDefaultLayout {data}>
	<slot slot="content" />
</EvidenceDefaultLayout>
