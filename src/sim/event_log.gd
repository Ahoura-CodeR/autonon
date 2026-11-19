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
	if append:
		load_existing(file_path)
	# a loaded game continues the log it was saved with instead of starting a second file
	_file = FileAccess.open(file_path, FileAccess.READ_WRITE if append else FileAccess.WRITE)
	if _file == null:
		push_warning("EventLog: cannot open %s" % file_path)
		return false
	if append:
		_file.seek_end()
	path = file_path
	return true


## Rebuild entries / type_counts from an existing JSONL file (resume after Load), so Report and
## Director see the whole history and not only what happens after F9. Keeps the last max_entries
## lines in memory; type_counts covers every readable line. Bad or half-written lines are skipped.
## Returns how many lines were read.
func load_existing(file_path: String) -> int:
	entries = []
	type_counts = {}
	if not FileAccess.file_exists(file_path):
		return 0
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return 0
	var read := 0
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var parsed: Variant = JSON.parse_string(line)
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = parsed
		read += 1
		var t := str(entry.get("type", "?"))
		type_counts[t] = int(type_counts.get(t, 0)) + 1
		entries.append(entry)
		if entries.size() > max_entries:
			entries = entries.slice(entries.size() - (max_entries - 2000))
	f.close()
	return read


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
