--!strict
--[[
	AudioEngine — StarterPlayerScripts/AudioEngine

	Procedural audio. Every sound is synthesised from Roblox's built-in
	pitch-shiftable assets rather than uploaded audio files, which means:
	  * zero upload cost and zero moderation delay
	  * no audio streaming hitch on mobile
	  * infinite variation from a handful of assets

	Sounds are pooled and reused. Creating a new Sound instance per tap would
	produce hundreds of instances per minute and stutter on low-end phones.
]]

local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local AudioEngine = {}

-- Roblox-provided SFX. These are stock assets available to every creator.
local LIBRARY = {
	tap = "rbxasset://sounds/electronicpingshort.wav",
	purchase = "rbxasset://sounds/bass.wav",
	reward = "rbxasset://sounds/victory.wav",
	error = "rbxasset://sounds/switch3.wav",
}

local pool: { [string]: { Sound } } = {}
local POOL_SIZE = 6

local settings = { sfxVolume = 0.7, musicVolume = 0.5, reducedMotion = false }

local group: SoundGroup
local musicGroup: SoundGroup? = nil
local music: Sound? = nil
local pendingPlay: (() -> ())? = nil
local eventSong: Sound? = nil -- see playEventSong

function AudioEngine.init()
	group = Instance.new("SoundGroup")
	group.Name = "GameSFX"
	group.Volume = settings.sfxVolume
	group.Parent = SoundService

	for name, asset in LIBRARY do
		pool[name] = {}
		for _ = 1, POOL_SIZE do
			local s = Instance.new("Sound")
			s.SoundId = asset
			s.SoundGroup = group
			s.Parent = SoundService
			table.insert(pool[name], s)
		end
	end
end

function AudioEngine.applySettings(s: { [string]: any })
	settings.sfxVolume = (s.sfxVolume or 70) / 100
	settings.musicVolume = (s.musicVolume or 50) / 100
	settings.reducedMotion = s.reducedMotion == true
	if group then
		group.Volume = settings.sfxVolume
	end
	if musicGroup then
		musicGroup.Volume = settings.musicVolume
	end
end

-- ---------------------------------------------------------- shared playlist
-- The admin playlist (MusicService) tells every client what to play. `startedAt`
-- is workspace:GetServerTimeNow(), so everyone hears roughly the same part.

-- `onFail` runs if Roblox does not load the audio in 10 s (usually because it
-- is private or the game is not allowed to use it).
function AudioEngine.playMusic(assetId: number, startedAt: number?, onFail: (() -> ())?)
	AudioEngine.lastManualPlay = startedAt or 0
	if not musicGroup then
		local g = Instance.new("SoundGroup")
		g.Name = "MusicaDelBarrio"
		g.Volume = settings.musicVolume
		g.Parent = SoundService
		musicGroup = g
	end
	if music then
		music:Destroy()
	end
	local s = Instance.new("Sound")
	s.Name = "Cancion"
	s.SoundId = "rbxassetid://" .. tostring(assetId)
	s.Looped = true
	s.Volume = 1
	s.SoundGroup = musicGroup
	s.Parent = SoundService
	music = s
	-- Keep listening after a slow load. Destroying the old sound disconnects Loaded.
	local function startLoaded()
		if music ~= s or not pendingPlay or not s.IsLoaded then return end
		if eventSong and eventSong.IsPlaying then return end
		pendingPlay = nil
		if startedAt and s.TimeLength > 0 then
			s.TimePosition = math.max(0, workspace:GetServerTimeNow() - startedAt) % s.TimeLength
		end
		s:Play()
	end
	pendingPlay = startLoaded
	s.Loaded:Once(startLoaded)
	startLoaded()
	if not s.IsLoaded then
		task.spawn(function()
			pcall(function() game:GetService("ContentProvider"):PreloadAsync({s}) end)
			startLoaded()
		end)
		task.delay(10,function()
			if music ~= s or s.IsLoaded then return end
			warn("[AudioEngine] Audio pendiente de carga: " .. tostring(assetId))
			if onFail then onFail() end
		end)
	end
end

function AudioEngine.stopMusic()
	pendingPlay = nil
	if music then
		music:Destroy()
		music = nil
	end
end

-- ---------------------------------------------------------- event song
-- An admin event song (🌮 Tacos) plays OVER the playlist: the playlist pauses
-- and resumes when the event ends. `ids` are tried in order until one loads.
local function getMusicGroup(): SoundGroup
	if not musicGroup then
		local g = Instance.new("SoundGroup")
		g.Name = "MusicaDelBarrio"
		g.Volume = settings.musicVolume
		g.Parent = SoundService
		musicGroup = g
	end
	return musicGroup :: SoundGroup
end

-- `startedAt` is workspace:GetServerTimeNow() when the event began, so a
-- late joiner hears the same part as everyone else.
function AudioEngine.playEventSong(ids: { number }, startedAt: number)
	AudioEngine.stopEventSong()
	local group = getMusicGroup()
	local s0 = Instance.new("Sound")
	eventSong = s0
	task.spawn(function()
		for _, id in ids do
			if eventSong ~= s0 then return end
			local s = s0
			s.Name = "CancionDelEvento"
			s.SoundId = "rbxassetid://" .. tostring(id)
			s.Looped = true
			s.Volume = 1
			s.SoundGroup = group
			s.Parent = SoundService
			local deadline = os.clock() + 8
			while not s.IsLoaded and os.clock() < deadline and eventSong == s do
				task.wait(0.25)
			end
			if eventSong ~= s then return end
			if s.IsLoaded and s.TimeLength > 0 then
				if music then music:Pause() end
				s.TimePosition = math.max(0, workspace:GetServerTimeNow() - startedAt) % s.TimeLength
				s:Play()
				return
			end
			-- this id did not load (private or removed): try the next one
		end
	end)
end

function AudioEngine.stopEventSong()
	if eventSong then
		eventSong:Destroy()
		eventSong = nil
		if pendingPlay then
			pendingPlay()
		elseif music and not music.IsPlaying and music.IsLoaded then
			music:Resume()
		end
	end
end

--- Plays a pooled sound. `pitch` lets one asset cover a whole musical range —
--- rising pitch on consecutive taps is what makes clicking feel good.
function AudioEngine.play(name: string, pitch: number?, volume: number?)
	if settings.sfxVolume <= 0 then
		return
	end
	local bank = pool[name]
	if not bank then
		return
	end

	-- find a free voice; if all are busy, steal the oldest
	local chosen: Sound? = nil
	for _, s in bank do
		if not s.IsPlaying then
			chosen = s
			break
		end
	end
	chosen = chosen or bank[1]
	if not chosen then
		return
	end

	chosen.PlaybackSpeed = pitch or 1
	chosen.Volume = volume or 1
	chosen:Play()
end

-- Combo pitch: consecutive taps climb a pentatonic scale, then reset when the
-- player pauses. Costs nothing and makes rapid tapping genuinely satisfying.
local PENTATONIC = { 1.0, 1.122, 1.26, 1.498, 1.682, 2.0 }
local comboIndex = 1
local lastTap = 0

function AudioEngine.playTap()
	local now = os.clock()
	if now - lastTap > 0.6 then
		comboIndex = 1
	else
		comboIndex = math.min(comboIndex + 1, #PENTATONIC)
	end
	lastTap = now
	AudioEngine.play("tap", PENTATONIC[comboIndex], 0.35)
end

function AudioEngine.playPurchase()
	AudioEngine.play("purchase", 1.0, 0.5)
end

function AudioEngine.playReward()
	AudioEngine.play("reward", 1.0, 0.6)
end

function AudioEngine.playError()
	AudioEngine.play("error", 0.8, 0.4)
end

--- Rarity-scaled fanfare: rarer hatches get a higher, brighter sting.
function AudioEngine.playHatch(rarity: string)
	local pitchByRarity = {
		Common = 0.9,
		Uncommon = 1.0,
		Rare = 1.15,
		Epic = 1.3,
		Legendary = 1.5,
		Mythic = 1.7,
	}
	AudioEngine.play("reward", pitchByRarity[rarity] or 1, 0.6)
end

return AudioEngine
