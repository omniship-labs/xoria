@tool
extends EditorPlugin
## Adds the export steps for the phone builds: the one that writes Xoria's
## native iPhone code into the Xcode project (export_plugin.gd), the one that
## puts its Android code into the Android build (android_export.gd), and the
## one that puts Google Play Games into the Google Play bundle
## (play_games_export.gd).

var _exports: Array[EditorExportPlugin] = []


func _enter_tree() -> void:
	for step: GDScript in [preload("res://addons/xoria_native/export_plugin.gd"),
			preload("res://addons/xoria_native/android_export.gd"),
			preload("res://addons/xoria_native/play_games_export.gd")]:
		var made: EditorExportPlugin = step.new()
		_exports.append(made)
		add_export_plugin(made)


func _exit_tree() -> void:
	for made in _exports:
		remove_export_plugin(made)
	_exports.clear()
