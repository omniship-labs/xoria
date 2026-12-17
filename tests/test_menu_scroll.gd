extends GutTest
## On a phone held sideways the Paused menu is taller than the screen: it
## scrolls, so Leave game can still be reached.

func test_a_short_screen_scrolls_the_menu() -> void:
	var host := Control.new()
	host.size = Vector2(700, 360)
	add_child_autofree(host)
	var menu := XoriaMenuScreen.new()
	host.add_child(menu)
	await wait_process_frames(3)
	var bar := menu.scroll.get_v_scroll_bar()
	assert_gt(bar.max_value, bar.page + 1.0, "content taller than the screen scrolls")
	assert_eq(menu.scroll.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_DISABLED)


func test_a_tall_screen_does_not_scroll() -> void:
	var host := Control.new()
	host.size = Vector2(700, 900)
	add_child_autofree(host)
	var menu := XoriaMenuScreen.new()
	host.add_child(menu)
	await wait_process_frames(3)
	var bar := menu.scroll.get_v_scroll_bar()
	assert_lte(bar.max_value, bar.page + 1.0, "everything fits")
