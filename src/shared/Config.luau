-- Everything you might want to tune lives here.
local Config = {
	-- Upload sounds/skin_sounds.ogg to Roblox (Creator Hub > Audio) and paste its id here.
	-- 0 = no sound (the game still runs).
	SOUND_ID = 0,

	-- If the Occupant looks inside out, or its skin looks scrambled, flip these (see README).
	MESH_FLIP_WINDING = false,
	MESH_FLIP_V = false,

	NIGHTS = 5,
	NIGHT_LENGTH = 210, -- seconds from 22:00 to 06:00
	START_HOUR = 22,
	END_HOUR = 30, -- 06:00 the next morning
	LOBBY_TIME = 10, -- in the house, after the whole tape has arrived
	LOBBY_TIME_STUDIO = 6,
	PARTY_WAIT = 30, -- longest wait for the rest of the tape to arrive in the house

	-- the lobby (menu)
	MAX_PARTY = 8, -- tapes can be for 1 to this many people
	PARTY_COUNTDOWN = 6, -- seconds between a tape filling up and leaving
	INTERMISSION = 14,
	MIN_PLAYERS = 1,

	WALK_SPEED = 13,
	HUNTER_DISTANCE = 55, -- how far behind you it shows up, outside
	HUNTER_CATCH = 3.6, -- this close, it has you
	HUNTER_SIZE = 1.15,
	CARRY_SPEED = 9,
	HUNT_SPEED = 17,

	-- per night (index = night)
	COPY_FIRST = { 22, 18, 15, 12, 10 }, -- seconds into the night before the first knock
	COPY_INTERVAL = { 62, 52, 44, 38, 32 },
	MAX_COPIES = { 1, 2, 2, 3, 3 },
	COPY_DEADLINE = { 95, 85, 80, 72, 65 }, -- seconds inside before it takes someone
	ALONE_TAKE = { 9, 8, 7, 6, 6 }, -- seconds alone with a copy before it takes you
	GIANT_STEP = { 9, 8, 7, 6, 5.5 }, -- (old outside threat, not used any more)
	-- outside it runs at you (see server/Hunter)
	HUNTER_WARN = { 3.2, 2.8, 2.4, 2.1, 1.8 }, -- seconds it stands still before it runs
	HUNTER_SPEED = { 17, 18, 19, 20, 21 }, -- studs per second (you walk at WALK_SPEED)
	POWER_CHANCE = { 0, 0.35, 0.5, 0.6, 0.7 }, -- chance per minute
	ANTENNA_CHANCE = { 0, 0.3, 0.4, 0.5, 0.55 },
	REPLACE_FROM_NIGHT = 4,
	REPLACE_INTERVAL = { 40, 60 },

	ALONE_RADIUS = 8,
	ALONE_OTHERS = 22,
	KNOCK_WAIT = 30, -- a copy waits this long at the door before finding another way in
	DOOR_OPEN_TIME = 4,
	STRUGGLE_PRESSES = 28,
	COPY_BREAK_FREE = { 9, 14 },

	-- the house's interior (inside / outside test), in studs
	INSIDE_MIN = Vector3.new(-58, -3, -28),
	INSIDE_MAX = Vector3.new(36, 15, 16),

	TELLS = { "shadow", "silent", "stare", "name", "tall", "flicker" },

	-- First person (always): field of view, how much the head moves when you walk, breathe and
	-- turn (1 = normal, 0.5 = half, 0 = still), and whether you see your own body looking down.
	FOV = 75,
	HEAD_BOB = 1,
	SHOW_BODY = true,

	-- Being taken: the Occupant tears the body in half (blood, the halves thrown, pools on the
	-- floor). false = it still grabs and lifts, but the body just vanishes. Strong gore raises the
	-- age rating Roblox asks for (see README).
	GORE = true,

	-- Studio only: number keys and letters for testing (see README)
	DEBUG_KEYS = true,
}

return Config
