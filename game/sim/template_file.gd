class_name TemplateFile
extends RefCounted
## Reads the JSON files in data/ that buildings are made from.


static func read(path: String) -> Variant:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		push_error("%s can't be read" % path)
	return parsed
