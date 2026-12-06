extends RefCounted


static func supported() -> bool:
	return OS.has_feature("linux") or OS.has_feature("windows") or OS.has_feature("macos")


static func interrupt(script: String, folder: String, phase: String, timeout_ms: int = 30000) -> bool:
	var marker := folder.path_join("crash_" + phase + ".ready")
	var log_path := ProjectSettings.globalize_path(marker + ".log")
	var args := PackedStringArray(["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"), "--log-file", log_path, "--script", script, "--", "crash-child", folder, phase])
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid <= 0:
		push_error("Unable to start child for " + phase)
		return false
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not FileAccess.file_exists(marker) and Time.get_ticks_msec() < deadline and OS.is_process_running(pid):
		OS.delay_msec(10)
	var reached := FileAccess.file_exists(marker) and FileAccess.get_file_as_string(marker) == phase
	var killed := OS.kill(pid) if OS.is_process_running(pid) else ERR_DOES_NOT_EXIST
	var log_text := FileAccess.get_file_as_string(log_path) if FileAccess.file_exists(log_path) else ""
	if not reached or killed != OK or log_text.contains("ERROR:"):
		push_error("Crash checkpoint %s: reached=%s, kill=%s\n%s" % [phase, reached, killed, log_text])
		return false
	print("Forced process termination: ", phase, " OK")
	return true


static func stop_here(folder: String, phase: String) -> void:
	var marker := folder.path_join("crash_" + phase + ".ready")
	var temporary := marker + ".tmp"
	assert(ProgressSaveStore.write_temporary(temporary, phase).is_empty())
	assert(DirAccess.rename_absolute(temporary, marker) == OK)
	OS.delay_msec(60000)
	push_error("Parent did not terminate crash child: " + phase)
