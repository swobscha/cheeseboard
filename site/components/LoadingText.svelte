<script>
	// Grey placeholder lines for a sentence whose numbers are still loading (styled in +layout.svelte).
	// Use as {#if query.ready} sentence {:else}<LoadingText/>{/if}; lines = lines of text the sentence takes.
	export let lines = 2;
</script>

<p class="loading-text" role="status" aria-label="Loading">
	{#each Array(lines) as _}<span></span>{/each}
</p>
