@tool
extends EditorPlugin
## Adds the iPhone export step that writes Xoria's native code into the Xcode
## project (export_plugin.gd).

var _export: EditorExportPlugin


func _enter_tree() -> void:
	_export = preload("res://addons/xoria_native/export_plugin.gd").new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null
