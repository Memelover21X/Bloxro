class_name MapStyles
extends RefCounted
## The maps on the vote board. "map" is which layout they use: the first three are
## the factory with different lighting and fog.

const ALL: Array[Dictionary] = [
	{
		"name": "THE FACTORY",
		"about": "Old lamps, cold floors",
		"map": GreyboxLevel.FACTORY,
		"lamp_color": Color(1.0, 0.72, 0.42),
		"lamp_energy": 1.6,
		"fog_color": Color(0.012, 0.016, 0.022),
		"fog_density": 0.045,
	},
	{
		"name": "BLACKOUT",
		"about": "The power is failing",
		"map": GreyboxLevel.FACTORY,
		"lamp_color": Color(0.5, 0.65, 0.9),
		"lamp_energy": 0.35,
		"fog_color": Color(0.004, 0.006, 0.01),
		"fog_density": 0.065,
	},
	{
		"name": "MELTDOWN",
		"about": "Red lights, thick smoke",
		"map": GreyboxLevel.FACTORY,
		"lamp_color": Color(1.0, 0.12, 0.05),
		"lamp_energy": 2.2,
		"fog_color": Color(0.05, 0.008, 0.004),
		"fog_density": 0.055,
	},
	{
		"name": "BACKROOMS",
		"about": "Yellow rooms, no way out",
		"map": GreyboxLevel.BACKROOMS,
		"lamp_color": Color(0.95, 0.82, 0.35),
		"lamp_energy": 0.0,
		"fog_color": Color(0.16, 0.14, 0.07),
		"fog_density": 0.035,
		# The whole map is lit evenly, by ceiling lights that can fail.
		"room_color": Color(1.0, 0.93, 0.68),
		"room_light": 0.75,
	},
]
