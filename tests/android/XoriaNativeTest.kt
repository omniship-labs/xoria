// The parts of the Android app's native code (addons/xoria_native/android) that
// need no Android: tests/android/run.sh compiles them with this and runs it.
// The rest is compiled by Godot's Android build in CI.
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

fun main() {
	links()
	outbox()
	if (failed > 0) {
		println("$failed failed")
		kotlin.system.exitProcess(1)
	}
}
