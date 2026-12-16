class_name XoriaPhotoSaver
extends RefCounted
## Where a photo from photo mode goes (issue #48, UX spec "Photo mode"):
##
## - Web: the browser downloads it.
## - Desktop: the player's Pictures folder, in Xoria.
## - Phone and tablet apps: the app's own Photos folder for now. Putting it in
##   the photo library or gallery needs a native plugin (Photos on iPhone,
##   MediaStore on Android), which comes with the phone builds.
##
## Everything here is plain file work, tested headless.

const SUBFOLDER := "Xoria"


## A file name that sorts by time and never clashes within a second:
## "Xoria 2026-12-16 02-41-07.png".
static func file_name(when: Dictionary) -> String:
	return "Xoria %04d-%02d-%02d %02d-%02d-%02d.png" % [when.year, when.month, when.day,
		when.hour, when.minute, when.second]


## The folder photos go into on this device ("" on the web, which downloads).
static func folder() -> String:
	if OS.has_feature("web"):
		return ""
	if OS.has_feature("mobile"):
		return ProjectSettings.globalize_path("user://photos")
	var pictures := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if pictures.is_empty():
		return ProjectSettings.globalize_path("user://photos")
	return pictures.path_join(SUBFOLDER)


## What to tell the player once it is saved.
static func saved_text() -> String:
	if OS.has_feature("web"):
		return "Downloaded"
	if OS.has_feature("mobile"):
		return "Saved in Xoria's photos"
	return "Saved to Pictures"


## Saves image as a PNG in dir (made if missing), or downloads it on the web
## when dir is "". Returns the path written ("" for a download), or an empty
## string and an error in the second slot when it fails.
static func save(image: Image, dir: String, when: Dictionary = Time.get_datetime_dict_from_system()) -> Array:
	if image == null or image.is_empty():
		return ["", ERR_INVALID_DATA]
	var name := file_name(when)
	if dir.is_empty():
		if OS.has_feature("web"):
			JavaScriptBridge.download_buffer(image.save_png_to_buffer(), name, "image/png")
			return ["", OK]
		return ["", ERR_FILE_BAD_PATH]
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK:
		return ["", err]
	var path := dir.path_join(name)
	# Two shots in the same second: number the second one.
	var n := 2
	while FileAccess.file_exists(path):
		path = dir.path_join(name.get_basename() + " (%d).png" % n)
		n += 1
	err = image.save_png(path)
	return [path if err == OK else "", err]
