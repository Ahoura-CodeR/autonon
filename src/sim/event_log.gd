class_name EventLog
extends RefCounted
## Structured simulation log: bounded in-memory buffer plus an append-only JSONL file.

var entries: Array = []
var max_entries: int = 20000
var type_counts: Dictionary = {}
var path: String = ""
var _file: FileAccess = null
var _pending: int = 0


func open(file_path: String, append: bool = false) -> bool:
	close()
	DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	# a loaded game continues the log it was saved with instead of starting a second file
	_file = FileAccess.open(file_path, FileAccess.READ_WRITE if append else FileAccess.WRITE)
	if _file == null:
		push_warning("EventLog: cannot open %s" % file_path)
		return false
	if append:
		_file.seek_end()
	path = file_path
	return true


func add(entry: Dictionary) -> void:
	entries.append(entry)
	if entries.size() > max_entries:
		entries = entries.slice(entries.size() - (max_entries - 2000))
	var t := str(entry.get("type", "?"))
	type_counts[t] = int(type_counts.get(t, 0)) + 1
	if _file != null:
		_file.store_line(JSON.stringify(entry))
		_pending += 1
		if _pending >= 25:
			_file.flush()
			_pending = 0


func close() -> void:
	if _file != null:
		_file.flush()
		_file.close()
		_file = null
