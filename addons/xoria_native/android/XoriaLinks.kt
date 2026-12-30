package dev.omniship.xoria

import java.net.URI
import java.net.URISyntaxException

/** Which links that open the app are Xoria's to act on. */
object XoriaLinks {
	/** The site of the invite links (net/invite_link.gd). */
	const val HOST = "xoria.omniship.dev"

	/**
	 * True for an invite link's address. Any app can start this one with any
	 * address, so what isn't the site's own front page is left alone; the game
	 * then reads only a code and a name from it.
	 */
	fun isOurs(url: String): Boolean {
		if (url.length > 2048) {
			return false
		}
		val uri = try {
			URI(url)
		} catch (e: URISyntaxException) {
			return false
		}
		return uri.scheme.equals("https", ignoreCase = true) &&
			uri.host.equals(HOST, ignoreCase = true) &&
			uri.userInfo == null && uri.port in listOf(-1, 443) &&
			(uri.path.isNullOrEmpty() || uri.path == "/")
	}
}
