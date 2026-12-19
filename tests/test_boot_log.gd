extends GutTest
## Launch milestones: one line each with the time since launch, written on
## every platform with a screen, so a phone that hangs at launch shows how far
## it got.


func test_a_milestone_line_says_what_and_when() -> void:
	assert_eq(XoriaBootLog.line("world drawn", 12345), "[boot] world drawn at 12.3 s")


func test_a_headless_run_logs_nothing() -> void:
	# The tests run headless: nothing is drawn, so nothing is timed.
	assert_eq(DisplayServer.get_name(), "headless")
	assert_false(XoriaBootLog.enabled())


func test_the_phone_apps_keep_a_log_file() -> void:
	assert_true(ProjectSettings.get_setting("debug/file_logging/enable_file_logging.mobile", false),
		"user://logs/godot.log on iPhone and Android")
