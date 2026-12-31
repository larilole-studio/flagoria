extends RefCounted

const FULL_SYNC := 6
const RELAY := 7
const RELAY_COMMAND := 3
const RELAY_HEADER := 6
const POSE_STAMP_TAG := 1 << 60
const STAMP_BYTES := 9
const INT64_VARIANT := 0xc2
const RPC_NODE_ID_MASK := 0x30
const RPC_NODE_ID_32 := 0x20
const UNCACHED_NODE_PATH := 0x80000000

var peers: Dictionary[int, Dictionary] = {}


static func now_usec() -> int:
	return int(Time.get_unix_time_from_system() * 1000000.0)


func record(peer: int, packet: PackedByteArray) -> void:
	var size := packet.size()
	if size == 0:
		return
	var pose := false
	if packet[0] != FULL_SYNC:
		pose = _is_stamped_pose(packet)
		if not pose:
			return
		size -= STAMP_BYTES
	var row: Dictionary = peers.get_or_add(peer, {"pose_frames": 0, "sync_frames": 0, "bytes": 0})
	row["pose_frames" if pose else "sync_frames"] += 1
	row.bytes += size + (2 if size < 126 else (4 if size < 65536 else 10))


static func _is_stamped_pose(packet: PackedByteArray) -> bool:
	if (
		packet.size() < RELAY_HEADER + STAMP_BYTES
		or packet[0] != RELAY
		or packet[1] != RELAY_COMMAND
		or (packet[RELAY_HEADER] & 7) != 0
	):
		return false
	var end := packet.size()
	if (packet[RELAY_HEADER] & RPC_NODE_ID_MASK) == RPC_NODE_ID_32:
		if end < RELAY_HEADER + 5 + STAMP_BYTES:
			return false
		var target := packet.decode_u32(RELAY_HEADER + 1)
		if target & UNCACHED_NODE_PATH:
			end = RELAY_HEADER + (target & 0x7fffffff)
	var stamp := end - STAMP_BYTES
	return (
		stamp > RELAY_HEADER
		and end <= packet.size()
		and packet[stamp] == INT64_VARIANT
		and packet.decode_u64(stamp + 1) >> 56 == POSE_STAMP_TAG >> 56
	)
