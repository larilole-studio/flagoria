extends RefCounted

const VERSION_SETTING := "application/config/version"
const COMMIT_SETTING := "application/config/build_commit"

static var _checkout_commit := ""


static func display(dedicated := false) -> String:
	var version := OS.get_environment("FLAGORIA_BUILD_VERSION") if dedicated else ""
	if version.is_empty():
		version = ProjectSettings.get_setting(VERSION_SETTING, "dev")
	var commit: String = ProjectSettings.get_setting(COMMIT_SETTING, "")
	if commit.is_empty():
		commit = OS.get_environment("FLAGORIA_BUILD_COMMIT")
	if commit.is_empty() and OS.has_feature("editor"):
		if _checkout_commit.is_empty():
			var output: Array = []
			var project_dir := ProjectSettings.globalize_path("res://")
			if (
				OS.execute("git", ["-C", project_dir, "rev-parse", "--short=8", "HEAD"], output)
				== 0
			):
				_checkout_commit = str(output[0]).strip_edges()
			else:
				_checkout_commit = "unknown"
		commit = _checkout_commit
	return "%s (%s)" % [version, commit if not commit.is_empty() else "unknown"]
