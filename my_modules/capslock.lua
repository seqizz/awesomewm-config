local my_theme = require('my_modules/my_theme')
local create_toggle_widget = require('my_modules/toggle_widget')
local awful = require('awful')
local gears = require('gears')
local Gio = require('lgi').Gio

local LED_DIR = '/sys/class/leds'

-- Seconds between a trigger and the read: X needs a moment to push a new lock
-- state out to the keyboard LEDs, and a burst of triggers (tag switch, restart)
-- collapses into one read.
local SETTLE = 0.15

local capslock = create_toggle_widget({
  check_cmd = "xset q",
  enabled_pattern = "Caps Lock:   on",
  disabled_pattern = "Caps Lock:   off",
  toggle_cmd = "xdotool key Caps_Lock",
  icon = my_theme.capslock_icon,
  color_enabled = '#ffffff',
  background_enabled = my_theme.warning_bg,
  tooltip_on = "Caps Lock on",
  tooltip_off = "Caps Lock off",
  visible_when_disabled = false,
})

-- Brightness files of every keyboard's Caps Lock LED.
local led_files = {}

local function scan_leds()
  led_files = {}
  local enumerator = Gio.File.new_for_path(LED_DIR):enumerate_children('standard::name', 0)
  if not enumerator then return end
  local info = enumerator:next_file()
  while info do
    local name = info:get_name()
    if name:match('::capslock$') then
      table.insert(led_files, LED_DIR .. '/' .. name .. '/brightness')
    end
    info = enumerator:next_file()
  end
  enumerator:close()
end

-- Lock state as the LEDs show it: true when any of them is lit, false when all
-- are dark, nil when no LED could be read at all.
local function read_leds()
  local seen = false
  for _, path in ipairs(led_files) do
    local f = io.open(path, 'r')
    if f then
      local value = tonumber(f:read('*l'))
      f:close()
      if value then
        seen = true
        if value > 0 then return true end
      end
    end
  end
  if seen then return false end
  return nil
end

-- The factory's check asks `xset q` in a subprocess. Kept as the answer for a
-- machine where no keyboard exposes a Caps Lock LED (tablet with only the
-- on-screen keyboard).
local check_with_xset = capslock.check

local settle_timer = gears.timer({
  timeout = SETTLE,
  single_shot = true,
  callback = function()
    local state = read_leds()
    if state == nil then
      -- LED paths are renumbered when a keyboard is plugged in again.
      scan_leds()
      state = read_leds()
    end
    if state == nil then
      check_with_xset(capslock)
    else
      capslock:set(state)
    end
  end,
})

-- Reads the lock state from sysfs, which costs no process. Every caller goes
-- through the settle timer.
function capslock:check()
  settle_timer:again()
end

-- Keyboard-grabbing popups (rofi, greenclip, ...) hold an active grab, which
-- beats the passive root grabs below, so a Caps_Lock press inside them is
-- invisible to awesome. Re-check on focus changes to resync afterwards.
-- Covers managed grabbers, including on their death (unmanage refocuses).
client.connect_signal('focus', function() capslock:check() end)

-- Rofi is override-redirect unless started with -normal-window, so awesome
-- never manages it and no client signal fires around it. Launch such grabbers
-- through this helper instead of awful.spawn to get a re-check when they exit.
function capslock.spawn_and_check(cmd)
  awful.spawn.easy_async(cmd, function() capslock:check() end)
end

-- Catch as many keypresses as possible, which could be accidental
capslock.possible_combinations = gears.table.join(
  awful.key({}, 'Caps_Lock', function() capslock:check() end),
  awful.key({ alt }, 'Caps_Lock', function() capslock:check() end),
  awful.key({ ctrl }, 'Caps_Lock', function() capslock:check() end),
  awful.key({ win }, 'Caps_Lock', function() capslock:check() end),
  awful.key({ win, alt }, 'Caps_Lock', function() capslock:check() end),
  awful.key({ win, ctrl }, 'Caps_Lock', function() capslock:check() end),
  awful.key({ 'Shift' }, 'Caps_Lock', function() capslock:check() end)
)

return capslock
