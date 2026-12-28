class_name MapStyles
extends RefCounted
## The maps on the vote board. For now they all share one layout, and differ
## only in their lighting and fog.

const ALL: Array[Dictionary] = [
	{
		"name": "THE FACTORY",
		"about": "Old lamps, cold floors",
		"lamp_color": Color(1.0, 0.72, 0.42),
		"lamp_energy": 1.6,
		"fog_color": Color(0.012, 0.016, 0.022),
		"fog_density": 0.045,
	},
	{
		"name": "BLACKOUT",
		"about": "The power is failing",
		"lamp_color": Color(0.5, 0.65, 0.9),
		"lamp_energy": 0.35,
		"fog_color": Color(0.004, 0.006, 0.01),
		"fog_density": 0.065,
	},
	{
		"name": "MELTDOWN",
		"about": "Red lights, thick smoke",
		"lamp_color": Color(1.0, 0.12, 0.05),
		"lamp_energy": 2.2,
		"fog_color": Color(0.05, 0.008, 0.004),
		"fog_density": 0.055,
	},
]
