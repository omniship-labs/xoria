class_name XoriaAudioLevels
extends RefCounted
## The Sound and Music buses the settings' sliders turn up and down. The Audio
## track plays effects on the Sound bus and music on the Music bus (Audio
## brief); the buses are made here if the project has none yet.

const SOUND_BUS := "Sound"
const MUSIC_BUS := "Music"


## Makes sure both buses exist, feeding Master. Returns their indexes.
static func ensure_buses() -> Array[int]:
	var out: Array[int] = []
	for bus_name in [SOUND_BUS, MUSIC_BUS]:
		var i := AudioServer.get_bus_index(bus_name)
		if i < 0:
			AudioServer.add_bus()
			i = AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus_name)
			AudioServer.set_bus_send(i, "Master")
		out.append(i)
	return out


## Sets a bus's level from 0 to 1. Zero mutes it.
static func set_level(bus_name: String, level: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		return
	level = clampf(level, 0.0, 1.0)
	AudioServer.set_bus_mute(i, level <= 0.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(level, 0.0001)))


static func apply(settings: XoriaSettings) -> void:
	ensure_buses()
	set_level(SOUND_BUS, settings.sound)
	set_level(MUSIC_BUS, settings.music)
