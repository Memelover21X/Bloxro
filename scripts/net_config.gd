class_name NetConfig
extends RefCounted
## Where the online relay lives. See server/README.md for setting one up.

## For example "wss://bloxro-relay.example.workers.dev". Empty means offline.
const ADDRESS := "wss://bloxro.tmclauncher.co.uk"


static func is_set_up() -> bool:
	return ADDRESS != ""


## Players only meet others who have the same version.
static func get_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))
