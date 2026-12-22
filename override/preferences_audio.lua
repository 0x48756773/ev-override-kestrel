PreferencesAudio = {}

-- The volume goes through the engine (Renderer.setSoundVolume), which knows whether OpenAL or, on macOS,
-- Core Audio plays the sounds, and reads it back for the checks (Renderer.soundVolume). OpenAL's listener is
-- set and read directly for an engine built before those calls.
local loaded, ffi = pcall(require, "ffi")
local function listener()
    if not loaded then return end
    ffi.cdef[[
        void *alcGetCurrentContext(void);
        void alListenerf(int param, float value);
        void alGetListenerf(int param, float *value);
    ]]
    local library = { Windows = "libopenal-1.dll", Linux = "libopenal.so.1",
        OSX = "/System/Library/Frameworks/OpenAL.framework/OpenAL" }
    local name = library[ffi.os]
    if not name then return end
    local ok, backend = pcall(ffi.load, name)
    if ok and backend.alcGetCurrentContext() ~= nil then return backend end
end

local gain = 0x100A
local audio, volume, muted
function PreferencesAudio.apply(level)
    volume = level
    if audio == nil then audio = listener() or false end
    local value = muted and 0 or volume / 8
    if Renderer.setSoundVolume then
        Renderer.setSoundVolume(value)
    elseif audio then
        audio.alListenerf(gain, value)
    end
end

function PreferencesAudio.update(focused)
    if focused == nil then focused = Renderer.windowFocused end
    local nextMuted = Preferences.flightExtrasEnabled() and Preferences.data.backgroundMute
        and focused == false or false
    if nextMuted == muted then return end
    muted = nextMuted
    if Renderer.setBackgroundMuted then Renderer.setBackgroundMuted(muted) end
    PreferencesAudio.apply(volume or Preferences.data.volume)
end

function PreferencesAudio.readGain()
    if Renderer.soundVolume then return Renderer.soundVolume end
    if not audio then return end
    local value = ffi.new("float[1]")
    audio.alGetListenerf(gain, value)
    return tonumber(value[0])
end

local intro
function PreferencesAudio.startIntro()
    if not Preferences.data.introMusic then return end
    local reference = Resource.Descriptor.typedIdentified("snd ", 30000)
    if not reference:valid() then return end
    intro = Legacy.Macintosh.Sound(reference)
    intro:play()
    return intro
end

function PreferencesAudio.stopIntro()
    if intro then intro:stop(); intro = nil end
end
