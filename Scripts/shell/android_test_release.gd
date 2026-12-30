extends RefCounted

const APK_URL_PREFIX := "https://github.com/larilole-studio/flagoria/releases/download/"

static var _release_tag := RegEx.create_from_string(
	"\\Av([0-9]+)\\.([0-9]+)\\.([0-9]+)(?:-test\\.([0-9]+))?\\z"
)


static func channel(tag: String) -> String:
	var version := _release_tag.search(tag)
	if version == null:
		return ""
	return "stable" if version.get_string(4).is_empty() else "test"


## Returns {tag, url} for the newest eligible update or an empty dictionary.
static func pick_update(releases_json: String, current_tag: String) -> Dictionary:
	var latest := _release_tag.search(current_tag)
	if latest == null:
		return {}
	var allow_tests := not latest.get_string(4).is_empty()
	var json := JSON.new()
	if json.parse(releases_json) != OK:
		return {}
	var releases: Array
	if json.data is Array:
		releases = json.data
	elif json.data is Dictionary and not allow_tests:
		releases = [json.data]
	else:
		return {}
	var update := {}
	for release in releases:
		if not release is Dictionary or release.get("draft", false) != false:
			continue
		var tag: Variant = release.get("tag_name")
		var assets: Variant = release.get("assets")
		if not tag is String or not assets is Array:
			continue
		var version := _release_tag.search(tag)
		if version == null or not _is_newer(version, latest):
			continue
		var is_test := not version.get_string(4).is_empty()
		if not is_same(release.get("prerelease"), is_test) or (is_test and not allow_tests):
			continue
		for asset in assets:
			if not asset is Dictionary:
				continue
			var asset_name: Variant = asset.get("name")
			var url: Variant = asset.get("browser_download_url")
			if (
				asset_name is String
				and asset_name.ends_with(".apk")
				and url is String
				and url.begins_with(APK_URL_PREFIX)
			):
				update = {"tag": tag, "url": url}
				latest = version
				break
	return update


static func _is_newer(candidate: RegExMatch, current: RegExMatch) -> bool:
	for index in range(1, 5):
		var candidate_part := candidate.get_string(index)
		var current_part := current.get_string(index)
		if index == 4 and candidate_part.is_empty() != current_part.is_empty():
			return candidate_part.is_empty()
		var candidate_number := candidate_part.lstrip("0")
		var current_number := current_part.lstrip("0")
		if candidate_number.length() != current_number.length():
			return candidate_number.length() > current_number.length()
		if candidate_number != current_number:
			return candidate_number > current_number
	return false
