package dev.omniship.xoria

/**
 * How messages go over Bluetooth, the same as on the iPhone (XoriaBle in
 * ios/XoriaNative.swift). Nothing here needs Android, so
 * tests/android/run.sh can test it.
 */
object XoriaBleWire {
	const val SERVICE = "8F3A1C20-6B5E-4D7A-9C41-2E7B0D5A6F10"
	/** Written to by the phone that connected. */
	const val INBOX = "8F3A1C21-6B5E-4D7A-9C41-2E7B0D5A6F10"
	/** Notifies the phone that connected. */
	const val OUTBOX = "8F3A1C22-6B5E-4D7A-9C41-2E7B0D5A6F10"
	/** A message longer than this (put together from its chunks) is dropped. */
	const val MAX_MESSAGE = 64 * 1024
	/** The longest value Bluetooth allows, whatever the link can carry. */
	const val MAX_VALUE = 512
	/** What a link carries before the two sides agree on more. */
	const val FIRST_MTU = 23

	/**
	 * A message in pieces that fit the link. Each starts with one byte: 1 when
	 * more of the message follows, 0 on its last piece.
	 */
	fun chunks(message: ByteArray, mtu: Int): List<ByteArray> {
		// Three bytes of every packet are Bluetooth's own.
		val size = (mtu - 3).coerceIn(20, MAX_VALUE) - 1
		val out = ArrayList<ByteArray>()
		var start = 0
		do {
			val end = minOf(message.size, start + size)
			val more: Byte = if (end < message.size) 1 else 0
			out.add(byteArrayOf(more) + message.copyOfRange(start, end))
			start = end
		} while (start < message.size)
		return out
	}

	/**
	 * The other phone's short token in what it advertises, or "". An iPhone
	 * can only advertise a name: "X" and the token, cut short to what fits.
	 * An Android phone can't choose a name without renaming the whole phone,
	 * so it puts the token in the service's data.
	 */
	fun token(name: String?, serviceData: ByteArray?): String {
		if (serviceData != null && serviceData.isNotEmpty()) {
			return String(serviceData, Charsets.US_ASCII)
		}
		return if (name != null && name.startsWith("X")) name.substring(1) else ""
	}

	/**
	 * Which of two phones connects, so a pair has one link: the one with the
	 * smaller token. A phone that can't advertise is never seen by the other,
	 * so it always connects.
	 */
	fun connects(mine: String, theirs: String, canAdvertise: Boolean): Boolean =
		theirs.isNotEmpty() && !mine.startsWith(theirs) && (!canAdvertise || mine < theirs)

	/** Puts the pieces of one link's messages back together. */
	class Joiner {
		private var partial = ByteArray(0)
		private var tooLong = false

		/** The whole message once its last piece is in, else null. */
		fun add(chunk: ByteArray): ByteArray? {
			if (chunk.isEmpty()) {
				return null
			}
			if (partial.size + chunk.size - 1 > MAX_MESSAGE) {
				tooLong = true
				partial = ByteArray(0)
			}
			if (!tooLong) {
				partial += chunk.copyOfRange(1, chunk.size)
			}
			if (chunk[0].toInt() != 0) {
				return null
			}
			val whole = if (tooLong) null else partial
			partial = ByteArray(0)
			tooLong = false
			return whole
		}
	}
}
