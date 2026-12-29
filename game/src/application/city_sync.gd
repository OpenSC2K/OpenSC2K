class_name CitySync
extends RefCounted
## Two-way city sync through a folder both devices can see. On iPad the player
## chooses an iCloud Drive folder with the system document picker; on macOS the
## same folder is the OpenSC2K folder in iCloud Drive.
##
## One JSON file in the synced folder stores the hash of each city at the last
## successful sync. A file changed on one side only is copied to the other.
## When both sides changed, the local copy is kept and the remote copy replaces
## it after a timestamped backup, so no city is silently lost.

const INDEX_FILE := "opensc2k-sync.json"
const CHUNK_SIZE := 1 << 16
const EXTENSIONS := ["sc2", "sc2x", "SC2", "SC2X"]


static func local_folder() -> String:
	return AppPaths.path("cities")


static func remote_folder() -> String:
	if OS.has_feature("ios"):
		return IosInput.sync_folder_path()

	return OS.get_environment("HOME").path_join(
		"Library/Mobile Documents/com~apple~CloudDocs/OpenSC2K/cities")


static func _city_files(folder: String) -> Dictionary:
	var result := {}

	if not DirAccess.dir_exists_absolute(folder):
		return result

	for name in DirAccess.get_files_at(folder):
		if name.get_extension() in EXTENSIONS:
			result[name] = folder.path_join(name)

	return result


static func _hash(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""

	var file := FileAccess.open(path, FileAccess.READ)

	if file == null:
		return ""

	var context := HashingContext.new()

	if context.start(HashingContext.HASH_SHA256) != OK:
		file.close()

		return ""

	while not file.eof_reached():
		var chunk := file.get_buffer(CHUNK_SIZE)

		if not chunk.is_empty():
			context.update(chunk)

	file.close()

	return context.finish().hex_encode()


static func _copy(from: String, to: String) -> bool:
	var source := FileAccess.open(from, FileAccess.READ)

	if source == null:
		return false

	var target := FileAccess.open(to, FileAccess.WRITE)

	if target == null:
		source.close()

		return false

	while not source.eof_reached():
		target.store_buffer(source.get_buffer(CHUNK_SIZE))

	target.close()
	source.close()

	return true


static func _read_index(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}

	var json := JSON.new()

	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}

	return json.data


static func sync() -> Dictionary:
	var result := {"pushed": 0, "pulled": 0, "conflicts": 0, "error": ""}
	var remote := remote_folder()
	var local := local_folder()

	if remote.is_empty() or not DirAccess.dir_exists_absolute(remote):
		result.error = "No sync folder is available."
		return result

	DirAccess.make_dir_recursive_absolute(local)
	var index_path := remote.path_join(INDEX_FILE)
	var index := _read_index(index_path)
	var local_files := _city_files(local)
	var remote_files := _city_files(remote)
	var names := PackedStringArray()

	for name in local_files:
		names.append(name)

	for name in remote_files:
		if not names.has(name):
			names.append(name)

	for name in names:
		var local_path := local.path_join(name)
		var remote_path := remote.path_join(name)
		var local_hash := _hash(local_path)
		var remote_hash := _hash(remote_path)
		var previous := str(index.get(name, ""))

		if local_hash == remote_hash:
			index[name] = local_hash
			continue

		var pull := local_hash.is_empty() or (local_hash == previous and remote_hash != previous)

		if remote_hash.is_empty() or (remote_hash == previous and local_hash != previous):
			pull = false

		if local_hash != previous and remote_hash != previous and not local_hash.is_empty() and not remote_hash.is_empty():
			# Both sides changed since the last sync. Keep the local file, but
			# preserve the remote one with a timestamped name.
			var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-")
			var backup := remote.path_join("%s.conflict-%s" % [name, stamp])
			_copy(remote_path, backup)
			result.conflicts += 1
			pull = false

		if pull:
			if _copy(remote_path, local_path):
				result.pulled += 1
		elif _copy(local_path, remote_path):
			result.pushed += 1

		# Record whichever side is now in the synced folder.
		index[name] = _hash(remote_path)

	var file := FileAccess.open(index_path, FileAccess.WRITE)

	if file != null:
		file.store_string(JSON.stringify(index))
		file.close()

	return result
