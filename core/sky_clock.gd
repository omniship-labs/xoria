class_name XoriaSkyClock
extends RefCounted
## Where the sun and the moon are, and how full the moon is, from the clock
## (the Sky theme, issue #21). Plain maths, no nodes, so it is tested headless.
##
## The game never asks where the player is, so it puts them at a middle
## latitude (45 degrees north) and reads the device's local clock as solar
## time: the sun rises in the east in the morning, is highest at noon and sets
## in the west, with longer days in summer. The moon's phase comes from the
## date; the moon rises about 50 minutes later each day, full opposite the sun
## and new beside it.

## Degrees north. A middle latitude, so days and nights both have room.
const LATITUDE := 45.0
## Earth's tilt, degrees.
const TILT := 23.44
## A known new moon: 6 January 2000, 18:14 UTC, as Unix time.
const NEW_MOON_UNIX := 947182440.0
## Days from one new moon to the next.
const SYNODIC_DAYS := 29.530588853

## Sun and moon above the horizon, in degrees; azimuth from north towards east.
var sun_elevation := 0.0
var sun_azimuth := 0.0
var moon_elevation := 0.0
var moon_azimuth := 0.0
## 0 new moon, 0.25 first quarter, 0.5 full, 0.75 last quarter.
var moon_phase := 0.0
## How much of the moon is lit, 0 to 1.
var moon_light := 0.0


## The sky now, from the device's clock.
static func now() -> XoriaSkyClock:
	var local := Time.get_datetime_dict_from_system()
	return at(local, Time.get_unix_time_from_system())


## The sky at a local date and time (a Time datetime dictionary) and the same
## moment as Unix time, for the moon.
static func at(local: Dictionary, unix: float) -> XoriaSkyClock:
	var s := XoriaSkyClock.new()
	var hours: float = local.hour + local.minute / 60.0 + local.get("second", 0) / 3600.0
	var day := day_of_year(local.year, local.month, local.day)
	# The sun's declination over the year, and its hour angle over the day.
	var declination := TILT * sin(TAU * (284.0 + day) / 365.0)
	var sun_hour_angle := (hours - 12.0) * 15.0
	var sun := position(declination, sun_hour_angle)
	s.sun_elevation = sun.x
	s.sun_azimuth = sun.y
	s.moon_phase = phase_at(unix)
	s.moon_light = (1.0 - cos(TAU * s.moon_phase)) * 0.5
	# The moon trails the sun by its phase of a day, and sits across the sky
	# from the sun's path when full.
	var moon := position(declination * cos(TAU * s.moon_phase),
		sun_hour_angle - s.moon_phase * 360.0)
	s.moon_elevation = moon.x
	s.moon_azimuth = moon.y
	return s


## How far through its cycle the moon is at a Unix time, 0 to 1.
static func phase_at(unix: float) -> float:
	var days := (unix - NEW_MOON_UNIX) / 86400.0
	return fposmod(days / SYNODIC_DAYS, 1.0)


## Day of the year, 1 to 366.
static func day_of_year(year: int, month: int, day: int) -> int:
	var start := Time.get_unix_time_from_datetime_dict({"year": year, "month": 1, "day": 1})
	var that := Time.get_unix_time_from_datetime_dict({"year": year, "month": month, "day": day})
	return int((that - start) / 86400) + 1


## Elevation and azimuth (degrees) of a body at a declination and hour angle,
## seen from LATITUDE.
static func position(declination: float, hour_angle: float) -> Vector2:
	var lat := deg_to_rad(LATITUDE)
	var dec := deg_to_rad(declination)
	var h := deg_to_rad(fposmod(hour_angle + 180.0, 360.0) - 180.0)
	var sin_el := sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(h)
	var el := asin(clampf(sin_el, -1.0, 1.0))
	var cos_az := (sin(dec) - sin(el) * sin(lat)) / maxf(cos(el) * cos(lat), 1e-6)
	var az := rad_to_deg(acos(clampf(cos_az, -1.0, 1.0)))
	# Before its highest point a body is in the east, after it in the west.
	if h > 0.0:
		az = 360.0 - az
	return Vector2(rad_to_deg(el), az)


## How much it is day: 0 at night, 1 once the sun is 6 degrees up, rising
## through twilight.
func daylight() -> float:
	return smoothstep(-6.0, 6.0, sun_elevation)


## The menus use the Light look while the sun is up, and Dark after sunset.
func is_day() -> bool:
	return sun_elevation > 0.0
