class_name SaveFile
extends RefCounted
## Writes a Simulation's whole state to one file and reads it back exactly.
##
## Layout: "FAPO", version (u32), SHA-256 of the payload, payload. The payload is
## Godot's binary Variant format, because its JSON changes floats and large ints.
## Every failure returns an Error and pushes a message saying what went wrong.

## Raise it when saved state changes shape. Other versions are refused.
const VERSION := 10

const _MAGIC := "FAPO"
const _HASH_AT := 8
const _PAYLOAD_AT := 40


## Save sim to path. The previous save there survives unless this one is safely
## on disk.
static func write(path: String, sim: Simulation) -> Error:
	var payload := var_to_bytes(sim.to_dict())
	var bytes := _MAGIC.to_ascii_buffer()
	bytes.resize(_HASH_AT)
	bytes.encode_u32(4, VERSION)
	bytes.append_array(_sha256(payload))
	bytes.append_array(payload)

	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return _fail(FileAccess.get_open_error(), "Can't save to %s: can't open %s" % [path, temp])
	file.store_buffer(bytes)
	file.close()
	# Godot buffers writes and doesn't report a full disk, so check what landed.
	if FileAccess.get_file_as_bytes(temp) != bytes:
		DirAccess.remove_absolute(temp)
		return _fail(ERR_FILE_CANT_WRITE, "Can't save to %s: the file didn't write fully (disk full?)" % path)
	var error := DirAccess.rename_absolute(temp, path)
	if error != OK:
		DirAccess.remove_absolute(temp)
		return _fail(error, "Can't save to %s: can't replace the old save" % path)
	return OK


## Load path into sim, which must have the same systems as when it was saved.
## On any error sim is left as it was.
static func read(path: String, sim: Simulation) -> Error:
	if not FileAccess.file_exists(path):
		return _fail(ERR_FILE_NOT_FOUND, "Can't load %s: there is no save there" % path)
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() and FileAccess.get_open_error() != OK:
		return _fail(FileAccess.get_open_error(), "Can't load %s: can't open it" % path)
	if bytes.slice(0, 4) != _MAGIC.to_ascii_buffer():
		return _fail(ERR_FILE_UNRECOGNIZED, "Can't load %s: it's not a save file" % path)
	if bytes.size() < _HASH_AT:
		return _fail(ERR_FILE_CORRUPT, "Can't load %s: it's damaged" % path)
	var version := bytes.decode_u32(4)
	if version != VERSION:
		return _fail(ERR_FILE_UNRECOGNIZED, "Can't load %s: it's save version %d, this game reads version %d" % [path, version, VERSION])
	var payload := bytes.slice(_PAYLOAD_AT)
	if payload.is_empty() or bytes.slice(_HASH_AT, _PAYLOAD_AT) != _sha256(payload):
		return _fail(ERR_FILE_CORRUPT, "Can't load %s: it's damaged" % path)
	var data: Variant = bytes_to_var(payload) # never allows objects
	if typeof(data) != TYPE_DICTIONARY:
		return _fail(ERR_INVALID_DATA, "Can't load %s: it doesn't hold simulation state" % path)
	return sim.from_dict(data)


static func _sha256(bytes: PackedByteArray) -> PackedByteArray:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		hashing.update(bytes)
	return hashing.finish()


static func _fail(error: Error, message: String) -> Error:
	push_error(message)
	return error
