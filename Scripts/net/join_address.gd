extends RefCounted

const DEFAULT_PORT := 9786
const PORT_MIN := 1
const PORT_MAX := 65535

const ERROR_EMPTY := "Enter the host's IP address"
const ERROR_ADDRESS := "Enter a hostname or an IPv4 address, and an optional port from 1 to 65535."
const ERROR_WEBSOCKET := "Enter a server URL starting with ws://, wss://, http://, or https://."
const ERROR_PORT := "Enter a port from 1 to 65535."
const ERROR_UNSUPPORTED := "Addresses with more than one colon are not supported. Enter a hostname or an IPv4 address, and an optional port from 1 to 65535."


static func parse(text: String) -> Dictionary:
	var endpoint := text.strip_edges()
	if endpoint.is_empty():
		return _parse_udp("localhost")
	var forced_udp := endpoint.to_lower().begins_with("udp://")
	if forced_udp:
		endpoint = endpoint.substr(6).strip_edges()
	elif endpoint.contains("://"):
		return _parse_websocket(endpoint)
	while endpoint.ends_with("/"):
		endpoint = endpoint.trim_suffix("/")
	var result := _parse_udp(endpoint)
	if result["ok"] and not forced_udp and not result["explicit"] and is_domain(result["host"]):
		result["websocket_url"] = "wss://%s:443" % str(result["host"]).to_lower()
		result["try_udp"] = true
	return result


static func is_domain(host: String) -> bool:
	return "." in host and not host.is_valid_ip_address()


static func _parse_udp(endpoint: String) -> Dictionary:
	var result := {
		"ok": false,
		"host": "",
		"port": DEFAULT_PORT,
		"explicit": false,
		"endpoint": endpoint,
		"error": "",
	}
	if endpoint.count(":") > 1 or endpoint.contains("[") or endpoint.contains("]"):
		result["error"] = ERROR_UNSUPPORTED
		return result
	var host := endpoint
	var port := DEFAULT_PORT
	var colon := endpoint.find(":")
	if colon >= 0:
		host = endpoint.substr(0, colon)
		var port_text := endpoint.substr(colon + 1)
		if host == "" or port_text == "" or not port_text.is_valid_int():
			result["error"] = ERROR_ADDRESS
			return result
		port = port_text.to_int()
		if port < PORT_MIN or port > PORT_MAX:
			result["error"] = ERROR_PORT
			return result
	if not _hostname_ok(host):
		result["error"] = ERROR_ADDRESS
		return result
	result["ok"] = true
	result["host"] = host
	result["port"] = port
	result["explicit"] = colon >= 0
	return result


static func _hostname_ok(host: String) -> bool:
	if host.is_empty() or host.length() > 253:
		return false
	for label in host.split(".", true):
		if label.is_empty() or label.length() > 63:
			return false
		if label.begins_with("-") or label.ends_with("-"):
			return false
		for i in label.length():
			var c := label.unicode_at(i)
			var digit := c >= 48 and c <= 57
			var lower := c >= 97 and c <= 122
			var upper := c >= 65 and c <= 90
			if not (digit or lower or upper or c == 45):
				return false
	return true


static func _parse_websocket(endpoint: String) -> Dictionary:
	var scheme := endpoint.get_slice("://", 0).to_lower()
	var remainder := endpoint.substr(scheme.length() + 3)
	var authority := remainder.replace("?", "/").get_slice("/", 0)
	scheme = {"http": "ws", "https": "wss"}.get(scheme, scheme)
	if (
		scheme not in ["ws", "wss"]
		or authority.is_empty()
		or "#" in remainder
		or " " in remainder
		or remainder.strip_escapes() != remainder
		or "://" in authority
	):
		return {"ok": false, "error": ERROR_WEBSOCKET}
	var result := _parse_udp(authority)
	if not result["ok"]:
		return {"ok": false, "error": ERROR_WEBSOCKET}
	var port := int(result["port"]) if result["explicit"] else (443 if scheme == "wss" else 80)
	var suffix := remainder.substr(authority.length())
	if suffix.begins_with("?"):
		suffix = "/" + suffix
	elif suffix.rstrip("/").is_empty():
		suffix = ""
	result["endpoint"] = "%s://%s%s" % [scheme, authority.to_lower(), suffix]
	result["port"] = port
	result["explicit"] = true
	result["websocket_url"] = "%s://%s:%d%s" % [scheme, result["host"].to_lower(), port, suffix]
	return result
