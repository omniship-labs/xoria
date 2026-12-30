package dev.omniship.xoria

/**
 * Messages on their way to the game, one JSON object per line. The native side
 * adds them on whatever thread Android calls it on; the game takes all of them
 * once a frame. A game that stops asking (the app is in the background) never
 * makes it grow past [limit]: the oldest go first.
 */
class XoriaOutbox(private val limit: Int = 512) {
	private val lines = ArrayDeque<String>()

	@Synchronized
	fun add(line: String) {
		lines.addLast(line)
		while (lines.size > limit) {
			lines.removeFirst()
		}
	}

	/** Everything waiting, a line each, or "" when there is nothing. */
	@Synchronized
	fun take(): String {
		if (lines.isEmpty()) {
			return ""
		}
		val text = lines.joinToString("\n")
		lines.clear()
		return text
	}
}
