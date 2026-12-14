extends GutTest
## The sky clock (Sky theme, issue #21): the sun rises in the east, is highest
## at noon and sets in the west, higher in summer than in winter, and the
## moon's phase and light follow the date.


func _at(month: int, day: int, hour: int, minute: int = 0) -> XoriaSkyClock:
	var local := {"year": 2026, "month": month, "day": day, "hour": hour, "minute": minute, "second": 0}
	var unix := Time.get_unix_time_from_datetime_dict(local)
	return XoriaSkyClock.at(local, unix)


func test_the_sun_is_highest_at_noon_in_the_south() -> void:
	var noon := _at(6, 21, 12)
	assert_almost_eq(noon.sun_elevation, 90.0 - 45.0 + 23.44, 0.5)
	assert_almost_eq(noon.sun_azimuth, 180.0, 1.0)
	assert_gt(noon.sun_elevation, _at(6, 21, 10).sun_elevation)
	assert_gt(noon.sun_elevation, _at(6, 21, 14).sun_elevation)


func test_morning_sun_is_in_the_east_and_evening_sun_in_the_west() -> void:
	var morning := _at(3, 20, 8)
	var evening := _at(3, 20, 16)
	assert_between(morning.sun_azimuth, 45.0, 135.0)
	assert_between(evening.sun_azimuth, 225.0, 315.0)
	assert_gt(morning.sun_elevation, 0.0)
	assert_gt(evening.sun_elevation, 0.0)


func test_the_sun_moves_every_minute() -> void:
	var a := _at(9, 1, 10, 0)
	var b := _at(9, 1, 10, 1)
	assert_ne(a.sun_elevation, b.sun_elevation)
	assert_ne(a.sun_azimuth, b.sun_azimuth)


func test_midnight_is_night_and_noon_is_day() -> void:
	var midnight := _at(12, 14, 0)
	assert_lt(midnight.sun_elevation, -6.0)
	assert_false(midnight.is_day())
	assert_eq(midnight.daylight(), 0.0)
	var noon := _at(12, 14, 12)
	assert_true(noon.is_day())
	assert_eq(noon.daylight(), 1.0)


func test_summer_days_are_longer_than_winter_days() -> void:
	# At 19:00 the sun is still up in June and long gone in December.
	assert_gt(_at(6, 21, 19).sun_elevation, 0.0)
	assert_lt(_at(12, 21, 19).sun_elevation, 0.0)


func test_moon_phase_on_known_dates() -> void:
	# New moon 11 Jan 2024 11:57 UTC, full moon 25 Jan 2024 17:54 UTC.
	var new_moon := Time.get_unix_time_from_datetime_string("2024-01-11T11:57:00")
	var full_moon := Time.get_unix_time_from_datetime_string("2024-01-25T17:54:00")
	var p_new := XoriaSkyClock.phase_at(new_moon)
	assert_true(p_new < 0.02 or p_new > 0.98, "new moon phase %f" % p_new)
	assert_almost_eq(XoriaSkyClock.phase_at(full_moon), 0.5, 0.02)


func test_a_full_moon_is_lit_and_up_at_midnight() -> void:
	var local := {"year": 2024, "month": 1, "day": 26, "hour": 0, "minute": 0, "second": 0}
	var sky := XoriaSkyClock.at(local, Time.get_unix_time_from_datetime_string("2024-01-26T00:00:00"))
	assert_gt(sky.moon_light, 0.95)
	assert_gt(sky.moon_elevation, 30.0)
	assert_between(sky.moon_azimuth, 150.0, 210.0)


func test_a_new_moon_gives_no_light() -> void:
	var local := {"year": 2024, "month": 1, "day": 11, "hour": 12, "minute": 0, "second": 0}
	var sky := XoriaSkyClock.at(local, Time.get_unix_time_from_datetime_string("2024-01-11T12:00:00"))
	assert_lt(sky.moon_light, 0.01)


func test_day_of_year() -> void:
	assert_eq(XoriaSkyClock.day_of_year(2026, 1, 1), 1)
	assert_eq(XoriaSkyClock.day_of_year(2026, 12, 31), 365)
	assert_eq(XoriaSkyClock.day_of_year(2024, 12, 31), 366)
