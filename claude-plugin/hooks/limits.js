// Tells seshka how much of the Claude plan is used, as Claude Code learns it with every answer.
// It leaves the percentages and reset times in a file seshka made for them, and nothing else. Without
// that file (seshka not installed, or on Linux, where it shows no limits) it does nothing.

/** What this session wrote last, one window a line, to tell news from an old number seen again. */
let last = new Map()

export const register = on => {
	on('session.measure', async ($, e, next) => {
		const windows = e.rateLimits.filter(limit => limit.kind === 'five_hour' || limit.kind === 'seven_day')
		// A session that sits idle is measured again when a window runs out. Its other numbers are old by
		// then, and must not replace what a working session wrote since.
		const answered = e.changed.includes('cost') || e.changed.includes('context')
		const moved = windows.some(limit => last.get(limit.kind) !== limit.percentUsed)
		if (windows.length > 0 && (answered || moved)) {
			last = new Map(windows.map(limit => [limit.kind, limit.percentUsed]))
			await tell($, windows)
		}
		return next(e)
	}).catch(($, e, next) => next(e))
}

const tell = async ($, windows) => {
	const home = await $.env.get('HOME')
	if (!home) return
	const file = `${home}/Library/Application Support/Seshka/limits.json`
	try {
		await $.fs.stat(file)
	} catch {
		return
	}
	const limits = windows.map(({ kind, percentUsed, resetsAt }) => ({ kind, percentUsed, resetsAt }))
	await $.fs.write(file, JSON.stringify({ at: Date.now(), limits }))
}
