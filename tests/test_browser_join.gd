extends GutTest
## Joining from a browser (issue #64): the QR code, the app serving the web
## build, and a browser page playing over a WebSocket with the app it came
## from.

const PATHS := ["user://test_browser_a.json", "user://test_browser_b.json"]
const ZIP := "user://test_xoria_web.zip"
const PORT := 48865

## "hi" at level M with mask 0, from a reference QR library.
const HI := [
	"#######....##.#######",
	"#.....#.####..#.....#",
	"#.###.#...###.#.###.#",
	"#.###.#..#.#..#.###.#",
	"#.###.#.#####.#.###.#",
	"#.....#..#.#..#.....#",
	"#######.#.#.#.#######",
	"..........#..........",
	"#.#.#.#..##.#...#..#.",
	"#.##......##.#.#.####",
	"....#.###.##.###.####",
	"..#.##.#.#.###.###.#.",
	"##.#..#.####.###..#..",
	"........#.....#...###",
	"#######..#..#...#..##",
	"#.....#..##...#...###",
	"#.###.#.###.#.#.#.#.#",
	"#.###.#..###.#.#.#.#.",
	"#.###.#.####.###.##.#",
	"#.....#..#####.###.#.",
	"#######.##.#.###.####",
]

var now := 1000


func _clock() -> int:
	return now


func before_each() -> void:
	var zip := ZIPPacker.new()
	zip.open(ZIP)
	zip.start_file("index.html")
	zip.write_file("<html>Xoria</html>".to_utf8_buffer())
	zip.close_file()
	zip.start_file("index.wasm")
	var big := PackedByteArray()
	big.resize(700 * 1024)
	big.fill(7)
	zip.write_file(big)
	zip.close_file()
	zip.close()


func after_each() -> void:
	for p in PATHS + [ZIP]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


# --- QR codes -----------------------------------------------------------------------

func test_qr_matches_the_reference() -> void:
	var m := XoriaQr.encode("hi", 0)
	var rows := []
	for row in m:
		var s := ""
		for d in row:
			s += "#" if d else "."
		rows.append(s)
	assert_eq(rows, HI)


func test_qr_picks_the_smallest_version() -> void:
	assert_eq(XoriaQr.encode("hi").size(), 21)
	assert_eq(XoriaQr.encode("http://192.168.100.200:47865/#K7RM").size(), 29, "version 3")
	assert_eq(XoriaQr.encode("x".repeat(106)).size(), 41, "version 6 at most")
	assert_eq(XoriaQr.encode("x".repeat(107)), [], "too long")


# --- Serving the web build ---------------------------------------------------------

func _host() -> XoriaWebHost:
	var w := XoriaWebHost.new()
	w.zip_path = ZIP
	w.http_port = PORT
	return w


## GETs a path from the host. Returns [status, body].
func _fetch(w: XoriaWebHost, path: String, method: int = HTTPClient.METHOD_GET) -> Array:
	var c := HTTPClient.new()
	c.connect_to_host("127.0.0.1", w.http_port)
	for i in 400:
		w.poll()
		c.poll()
		if c.get_status() == HTTPClient.STATUS_CONNECTED:
			break
		OS.delay_msec(5)
	c.request(method, path, [])
	var body := PackedByteArray()
	for i in 2000:
		w.poll()
		c.poll()
		var st := c.get_status()
		if st == HTTPClient.STATUS_BODY:
			body.append_array(c.read_response_body_chunk())
		elif st != HTTPClient.STATUS_REQUESTING and c.has_response() and st != HTTPClient.STATUS_BODY:
			break
		elif st == HTTPClient.STATUS_DISCONNECTED or st == HTTPClient.STATUS_CONNECTION_ERROR:
			break
		OS.delay_msec(2)
	var code := c.get_response_code()
	c.close()
	return [code, body]


func test_the_app_serves_its_web_build() -> void:
	var w := _host()
	assert_true(w.start())
	var page := _fetch(w, "/")
	assert_eq(page[0], 200)
	assert_eq((page[1] as PackedByteArray).get_string_from_utf8(), "<html>Xoria</html>")
	var wasm := _fetch(w, "/index.wasm")
	assert_eq(wasm[0], 200)
	assert_eq((wasm[1] as PackedByteArray).size(), 700 * 1024, "big files arrive whole")
	assert_eq(_fetch(w, "/../secret")[0], 404)
	assert_eq(_fetch(w, "/nothing.js")[0], 404)
	assert_eq(_fetch(w, "/", HTTPClient.METHOD_POST)[0], 405)
	w.stop()


func test_no_web_build_no_serving() -> void:
	var w := XoriaWebHost.new()
	w.zip_path = "user://no_such.zip"
	assert_false(w.start())
	assert_false(w.is_serving())


# --- A browser plays with the app ----------------------------------------------------

func test_a_browser_page_asks_the_app_to_play() -> void:
	var app_link := XoriaEnetTransport.new()
	app_link.discovery_port = 0
	app_link.beacon_targets = []
	app_link.local_ip = "127.0.0.1"
	app_link.clock = _clock
	app_link.web.zip_path = ZIP
	app_link.web.http_port = PORT
	var page := XoriaSocketTransport.new()
	page.url = "ws://127.0.0.1:%d" % (PORT + 1)
	page.clock = _clock
	var alex := XoriaNearbyLobby.new(app_link, XoriaNearbyGames.load_from(PATHS[0]), "aaaa0001", "Alex")
	var sam := XoriaNearbyLobby.new(page, XoriaNearbyGames.load_from(PATHS[1]), "bbbb0002", "Sam")
	alex.open()
	assert_string_starts_with(alex.browser_link(), "http://127.0.0.1:%d/#" % PORT)
	sam.ask_first_found()
	sam.open()
	var asked := false
	for i in 400:
		alex.poll()
		sam.poll()
		if alex.pending.size() == 1:
			asked = true
			break
		now += 20
		OS.delay_msec(5)
	assert_true(asked, "the app is asked to play")
	assert_eq(alex.name_of("bbbb0002"), "Sam")
	assert_true(alex.accept(alex.pending.keys()[0]))
	for i in 400:
		alex.poll()
		sam.poll()
		if sam.current != null:
			break
		OS.delay_msec(5)
	assert_not_null(sam.current, "the game is on in the browser")
	var side: XoriaNearbyLobby = alex if alex.current.is_my_turn() else sam
	assert_true(side.current.play(side.current.board().legal_moves()[0]))
	for i in 400:
		alex.poll()
		sam.poll()
		if alex.current.record.move_count() == 1 and sam.current.record.move_count() == 1:
			break
		OS.delay_msec(5)
	assert_eq(sam.current.record.move_count(), 1)
	assert_eq(alex.current.record.move_count(), 1)
	page.close()
	app_link.close()
