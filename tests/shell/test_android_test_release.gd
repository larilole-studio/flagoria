extends "res://tests/helpers/test_helpers.gd"

const TestRelease := preload("res://Scripts/shell/android_test_release.gd")
const APK_URL := (
	"https://github.com/larilole-studio/flagoria/releases/download/"
	+ "v1.10.0-test.10/flagoria.apk"
)
const APK := """{"name":"flagoria.apk","browser_download_url":"%s"}""" % APK_URL
const RELEASE := """{"tag_name":"%s","draft":%s,"prerelease":%s,"assets":[%s]}"""


func _test_android_test_release() -> int:
	print("-- test_android_test_release")
	var published := RELEASE % ["v1.10.0-test.10", "false", "true", APK]
	var draft := RELEASE % ["v2.0.0-test.1", "true", "true", APK]
	var no_apk := RELEASE % ["v1.11.0-test.1", "false", "true", '{"name":"source.zip"}']
	var stable := RELEASE % ["v2.0.0", "false", "false", APK]
	var next_test := RELEASE % ["v2.1.0-test.2", "false", "true", APK]
	var next_stable := RELEASE % ["v2.1.0", "false", "false", APK]
	var mislabelled_stable := RELEASE % ["v3.0.0", "false", "true", APK]
	var mislabelled_test := RELEASE % ["v3.0.0-test.1", "false", "false", APK]
	var mixed := (
		"[" + ",".join([next_test, mislabelled_stable, next_stable, mislabelled_test]) + "]"
	)
	var expected := {"tag": "v1.10.0-test.10", "url": APK_URL}
	var cases := [
		["pre-release", "[" + published + "]", "v1.10.0-test.9", expected],
		["equal", "[" + published + "]", "v1.10.0-test.10", {}],
		["older", "[" + published + "]", "v1.10.0-test.11", {}],
		["patch", "[" + published + "]", "v1.10.1-test.1", {}],
		["major", "[" + published + "]", "v2.0.0-test.1", {}],
		["only drafts", "[" + draft + "]", "v1.0.0-test.1", {}],
		["no APK", "[" + no_apk + "]", "v1.0.0-test.1", {}],
		["malformed JSON", "[invalid", "v1.0.0-test.1", {}],
		["wrong top-level type", "{}", "v1.0.0-test.1", {}],
		["empty", "[]", "v1.0.0-test.1", {}],
		["test to stable", "[" + stable + "]", "v1.4.0-test.47", {"tag": "v2.0.0", "url": APK_URL}],
		[
			"stable replaces same-version test",
			"[" + stable + "]",
			"v2.0.0-test.99",
			{"tag": "v2.0.0", "url": APK_URL}
		],
		[
			"newer test from next minor",
			"[" + next_test + "]",
			"v1.4.0-test.47",
			{"tag": "v2.1.0-test.2", "url": APK_URL}
		],
		["stable skips newer test", "[" + next_test + "]", "v2.0.0", {}],
		["stable skips equal", "[" + stable + "]", "v2.0.0", {}],
		["stable to stable", mixed, "v2.0.0", {"tag": "v2.1.0", "url": APK_URL}],
		["latest stable response", next_stable, "v2.0.0", {"tag": "v2.1.0", "url": APK_URL}],
		["latest stable cannot offer a test", next_test, "v2.0.0", {}],
		[
			"stable sorts above same-version tests",
			mixed,
			"v2.0.0-test.1",
			{"tag": "v2.1.0", "url": APK_URL}
		],
		["test skips a prior stable", "[" + stable + "]", "v2.1.0-test.2", {}],
		["dev build", "[" + published + "]", "dev", {}],
		["PR build", "[" + published + "]", "v0.0.0-pr", {}],
		[
			"missing download URL",
			"[" + RELEASE % ["v2.0.0-test.1", "false", "true", '{"name":"test.apk"}'] + "]",
			"v1.0.0-test.1",
			{}
		],
		[
			"unsorted",
			(
				"["
				+ (
					","
					. join(
						[
							RELEASE % ["v1.10.0-test.9", "false", "true", APK],
							no_apk,
							published,
							draft,
							"null",
							RELEASE % ["v1.9.9-test.99", "false", "true", APK],
						]
					)
				)
				+ "]"
			),
			"v1.9.0-test.8",
			expected
		],
	]
	var failures := 0
	for entry in cases:
		var actual := TestRelease.pick_update(entry[1], entry[2])
		if actual != entry[3]:
			printerr("  FAIL: %s expected %s, got %s" % [entry[0], entry[3], actual])
			failures += 1
	return failures
