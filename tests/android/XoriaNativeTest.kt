// The parts of the Android app's native code (addons/xoria_native/android) that
// need no Android: tests/android/run.sh compiles them with this and runs it.
// The rest is compiled by Godot's Android build in CI.
import dev.omniship.xoria.XoriaBleWire
import dev.omniship.xoria.XoriaLinks
import dev.omniship.xoria.XoriaOutbox

private var failed = 0

private fun check(what: String, ok: Boolean) {
	println((if (ok) "ok   " else "FAIL ") + what)
	if (!ok) {
		failed++
	}
}

private fun links() {
	for (url in listOf(
		"https://xoria.omniship.dev/?join=KQ7RMP&from=Sunny%20Cloud",
		"https://xoria.omniship.dev?join=KQ7RMP",
		"HTTPS://Xoria.Omniship.dev/?join=KQ7RMP",
		"https://xoria.omniship.dev:443/?join=KQ7RMP",
	)) {
		check("opens $url", XoriaLinks.isOurs(url))
	}
	for (url in listOf(
		"http://xoria.omniship.dev/?join=KQ7RMP",
		"https://xoria.omniship.dev.example.com/?join=KQ7RMP",
		"https://example.com/?u=https://xoria.omniship.dev/?join=KQ7RMP",
		"https://me@xoria.omniship.dev/?join=KQ7RMP",
		"https://xoria.omniship.dev:8443/?join=KQ7RMP",
		"https://xoria.omniship.dev/about/privacy/",
		"https://xoria.omniship.dev/latest/?join=KQ7RMP",
		"javascript:alert(1)",
		"not a link",
		"",
		"https://xoria.omniship.dev/?join=" + "A".repeat(3000),
	)) {
		check("leaves ${url.take(70)}", !XoriaLinks.isOurs(url))
	}
}

private fun outbox() {
	val box = XoriaOutbox(3)
	check("nothing waiting is nothing", box.take() == "")
	box.add("a")
	box.add("b")
	check("a line each, in order", box.take() == "a\nb")
	check("and only once", box.take() == "")
	for (line in listOf("1", "2", "3", "4")) {
		box.add(line)
	}
	check("the oldest go when the game stops asking", box.take() == "2\n3\n4")
}

private fun bluetooth() {
	val wire = XoriaBleWire
	fun hex(b: ByteArray) = b.joinToString("") { "%02x".format(it) }
	check("a short message is one chunk", wire.chunks("hi".toByteArray(), 185).map(::hex) == listOf("006869"))
	check("an empty one too", wire.chunks(ByteArray(0), 185).map(::hex) == listOf("00"))
	// 23 is what every link carries: 20 bytes, one of them ours.
	val long = ByteArray(40) { it.toByte() }
	val cut = wire.chunks(long, 23)
	check("a long one is cut to the link", cut.map { it.size } == listOf(20, 20, 3))
	check("and says when more follows", cut.map { it[0].toInt() } == listOf(1, 1, 0))
	check("never past what Bluetooth allows", wire.chunks(ByteArray(2000), 527).maxOf { it.size } == 512)
	for (size in listOf(0, 1, 19, 20, 38, 500, 5000)) {
		for (mtu in listOf(23, 185, 517)) {
			val message = ByteArray(size) { (it * 7).toByte() }
			val joiner = XoriaBleWire.Joiner()
			val got = wire.chunks(message, mtu).mapNotNull { joiner.add(it) }
			check("$size bytes over $mtu come back whole", got.size == 1 && got[0].contentEquals(message))
		}
	}
	val joiner = XoriaBleWire.Joiner()
	val piece = ByteArray(500)
	piece[0] = 1
	var kept = 0
	for (i in 0 until 200) {
		kept += if (joiner.add(piece) != null) 1 else 0
	}
	check("a message without end is dropped", kept == 0 && joiner.add(byteArrayOf(0)) == null)
	check("and the next one is whole", joiner.add(byteArrayOf(0, 5))?.toList() == listOf<Byte>(5))
	check("an empty write is nothing", joiner.add(ByteArray(0)) == null)

	check("an iPhone's token is in its name", wire.token("X12ab", null) == "12ab")
	check("an Android phone's in the service's data", wire.token("Pixel 9", "12ab34cd56ef".toByteArray()) == "12ab34cd56ef")
	check("another device has none", wire.token("Speaker", null) == "" && wire.token(null, null) == "")
	val low = "12ab34cd56ef"
	val high = "9f0c4e06e3c9"
	check("the smaller token connects", wire.connects(low, high, true) && !wire.connects(high, low, true))
	check("also when the name was cut short", wire.connects(low, high.take(7), true) && !wire.connects(high, low.take(7), true))
	check("never to itself", !wire.connects(low, low, true) && !wire.connects(low, low.take(7), false))
	check("a phone that can't advertise always does", wire.connects(high, low, false))
}

fun main() {
	links()
	outbox()
	bluetooth()
	if (failed > 0) {
		println("$failed failed")
		kotlin.system.exitProcess(1)
	}
}
