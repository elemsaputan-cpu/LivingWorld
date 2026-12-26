extends Node
## Session boundary for offline, LAN and online play. Foundation only:
## no gameplay is replicated yet. The host (or offline device) is the authority.

enum Mode { OFFLINE, HOST, CLIENT }

const DEFAULT_PORT := 24565
const MAX_CLIENTS := 8

var mode: Mode = Mode.OFFLINE


func _ready() -> void:
	# Deferred so the peer is not closed while it is still being polled.
	multiplayer.connection_failed.connect(leave, CONNECT_DEFERRED)
	multiplayer.server_disconnected.connect(leave, CONNECT_DEFERRED)


func host(port: int = DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		mode = Mode.HOST
	return err


func join(address: String, port: int = DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err == OK:
		multiplayer.multiplayer_peer = peer
		mode = Mode.CLIENT
	return err


func leave() -> void:
	if mode != Mode.OFFLINE:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = Mode.OFFLINE


func is_authority() -> bool:
	return mode != Mode.CLIENT
