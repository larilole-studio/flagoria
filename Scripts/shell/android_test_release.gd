extends RefCounted

const APK_URL_PREFIX := "https://github.com/larilole-studio/flagoria/releases/download/"

static var _test_tag := RegEx.create_from_string(
	"\\Av([0-9]+)\\.([0-9]+)\\.([0-9]+)-test\\.([0-9]+)\\z"
)


static func is_test_tag(tag: String) -> bool:
	return _test_tag.search(tag) != null


## Returns {tag, url} for the newest eligible update or an empty dictionary.
static func pick_update(releases_json: String, current_tag: String) -> Dictionary:
	var latest := _test_tag.search(current_tag)
	if latest == null:
		return {}
	var json := JSON.new()
	if json.parse(releases_json) != OK or not json.data is Array:
		return {}
	var update := {}
	for release in json.data:
		if not release is Dictionary or release.get("draft", false) != false:
			continue
		var tag: Variant = release.get("tag_name")
		var assets: Variant = release.get("assets")
		if not tag is String or not assets is Array:
			continue
		var version := _test_tag.search(tag)
		if version == null or not _is_newer(version, latest):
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
		var candidate_number := candidate.get_string(index).lstrip("0")
		var current_number := current.get_string(index).lstrip("0")
		if candidate_number.length() != current_number.length():
			return candidate_number.length() > current_number.length()
		if candidate_number != current_number:
			return candidate_number > current_number
	return false
