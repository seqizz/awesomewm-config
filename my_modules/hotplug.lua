-- Announces devices that appear or disappear with an OSD toast: USB devices
-- from a udev monitor, and optionally audio cards from PulseAudio/PipeWire.
-- The value is in the events the operator did not cause (a dropped headset, a
-- loose cable, a dock that half disconnects), so a burst is folded into one
-- toast and the re-enumeration after a resume is kept quiet.
--
-- Loaded before beautiful.init(), so the OSD is reached through the global
-- `osd` (set by rc_fn_actions.lua) at run time only.
local awful = require('awful')
local gears = require('gears')
local lgi = require('lgi')
local Gio, GLib = lgi.Gio, lgi.GLib

-- {{{ configuration

-- Audio cards. Off by default: pasystray already reports them.
local AUDIO = false

-- Events closer together than this end up in the same toast. A dock brings its
-- devices up one after the other, each restarting the wait.
local SETTLE = 0.6
-- After a resume the kernel re-enumerates devices that lost power in between,
-- which reads as a wave of unplug/plug for hardware nobody touched.
local RESUME_QUIET = 5
-- A toast that lists several devices needs longer to read than the default.
local BATCH_TIMEOUT = 4
-- Delay before a monitor that exited is started again.
local RESPAWN = 5

-- Devices that are never announced, as lowercase plain substrings of the name
-- shown in the toast (e.g. 'fingerprint', 'bluetooth radio').
local IGNORE_NAMES = {}

local debug = false

-- }}}

local function dbg(msg)
  if debug or printmore then
    debug_print('[hotplug] ' .. msg, true)
  end
end

-- {{{ batching

local KIND = {
  usb = { label = 'USB', icon = 'usb' },
  audio = { label = 'Audio', icon = 'headphones' },
}

local pending = {} -- { kind, action = 'add' | 'remove', name }
local asleep = false
local quiet_until = 0

local function now() return GLib.get_monotonic_time() / 1e6 end

local function ignored(name)
  local lower = name:lower()
  for _, fragment in ipairs(IGNORE_NAMES) do
    if lower:find(fragment, 1, true) then
      return true
    end
  end
  return false
end

local function flush()
  local batch = pending
  pending = {}
  if #batch == 0 or not osd then
    return
  end

  local first = batch[1]
  if #batch == 1 then
    osd.toast(first.name, {
      icon = KIND[first.kind].icon,
      sub = KIND[first.kind].label .. (first.action == 'add' and ' connected' or ' disconnected'),
    })
    return
  end

  local added, removed, same_kind = 0, 0, true
  for _, ev in ipairs(batch) do
    if ev.action == 'add' then
      added = added + 1
    else
      removed = removed + 1
    end
    same_kind = same_kind and ev.kind == first.kind
  end

  -- a batch going both ways marks each name with its direction
  local mixed = added > 0 and removed > 0
  local names = {}
  for _, ev in ipairs(batch) do
    names[#names + 1] = (mixed and (ev.action == 'add' and '+' or '-') or '') .. ev.name
  end

  local title
  if mixed then
    title = string.format('%d connected, %d disconnected', added, removed)
  else
    title = string.format('%d devices %s', #batch, added > 0 and 'connected' or 'disconnected')
  end

  osd.toast(title, {
    icon = KIND[same_kind and first.kind or 'usb'].icon,
    sub = table.concat(names, ', '),
    timeout = BATCH_TIMEOUT,
  })
end

local settle_timer = gears.timer({
  timeout = SETTLE,
  single_shot = true,
  callback = flush,
})

local function announce(kind, action, name)
  if asleep or now() < quiet_until then
    dbg('quiet, dropped: ' .. action .. ' ' .. name)
    return
  end
  if ignored(name) then
    dbg('ignored: ' .. action .. ' ' .. name)
    return
  end

  dbg(action .. ' ' .. kind .. ' ' .. name)
  pending[#pending + 1] = { kind = kind, action = action, name = name }
  settle_timer:again()
end

-- }}}

-- {{{ suspend tracking

-- logind sends PrepareForSleep(true) before the machine goes down and
-- PrepareForSleep(false) once it is back. Events queued in between are
-- delivered right after the thaw, ahead of the second signal, hence the flag
-- next to the deadline.
local function watch_sleep()
  local ok, bus = pcall(Gio.bus_get_sync, Gio.BusType.SYSTEM, nil)
  if not ok or not bus then
    dbg('no system bus, resume bursts are not suppressed')
    return
  end

  bus:signal_subscribe(
    'org.freedesktop.login1',
    'org.freedesktop.login1.Manager',
    'PrepareForSleep',
    '/org/freedesktop/login1',
    nil,
    Gio.DBusSignalFlags.NONE,
    function(_, _, _, _, _, params)
      local going_down = params:get_child_value(0):get_boolean()
      dbg('PrepareForSleep ' .. tostring(going_down))
      if going_down then
        asleep = true
        return
      end
      asleep = false
      quiet_until = now() + RESUME_QUIET
      pending = {}
    end
  )
end

-- }}}

-- {{{ line followers

local followers = {} -- name -> pid
local stopping = false

-- Runs a long-lived command and feeds its stdout to on_line, starting it again
-- when it exits (udevd or the sound server restarting takes the monitor down).
local function follow(name, cmd, on_line, on_start)
  local pid = awful.spawn.with_line_callback(cmd, {
    stdout = on_line,
    stderr = function(line) dbg(name .. ' stderr: ' .. line) end,
    exit = function(reason, code)
      dbg(name .. ' exit: ' .. tostring(reason) .. ' ' .. tostring(code))
      followers[name] = nil
      if stopping then
        return
      end
      gears.timer.start_new(RESPAWN, function()
        follow(name, cmd, on_line, on_start)
        return false
      end)
    end,
  })

  -- a string is the spawn error (binary missing), and no exit callback follows
  if type(pid) ~= 'number' then
    dbg(name .. ' did not start: ' .. tostring(pid))
    return
  end

  followers[name] = pid
  if on_start then
    on_start()
  end
end

-- The monitors would otherwise outlive a restart until their next write hits
-- the closed pipe, one more of each per restart.
awesome.connect_signal('exit', function()
  stopping = true
  for _, pid in pairs(followers) do
    awesome.kill(pid, awesome.unix_signal.SIGTERM)
  end
end)

-- }}}

-- {{{ usb

-- udev spells bytes it considers unsafe as \xNN in the *_ENC properties
local function unescape(s)
  return (s:gsub('\\x(%x%x)', function(hex) return string.char(tonumber(hex, 16)) end))
end

local function tidy(s) return (s:gsub('%c', ' '):gsub('%s+', ' '):gsub('^ ', ''):gsub(' $', '')) end

-- The device's own string, or the hwdb entry when the device has none (udev
-- then repeats the numeric id in its place).
local function usb_string(props, field)
  local own = props['ID_' .. field .. '_ENC']
  own = own and unescape(own) or (props['ID_' .. field] or ''):gsub('_', ' ')
  own = tidy(own)

  if own == '' or own == props['ID_' .. field .. '_ID'] then
    return tidy(props['ID_' .. field .. '_FROM_DATABASE'] or '')
  end
  return own
end

local function usb_name(props)
  local vendor = usb_string(props, 'VENDOR')
  local model = usb_string(props, 'MODEL')

  if model == '' then
    return vendor ~= '' and vendor or nil
  end
  -- many products already carry the vendor in the product string
  if vendor == '' or model:lower():sub(1, #vendor) == vendor:lower() then
    return model
  end
  return vendor .. ' ' .. model
end

-- names as seen at plug time, for a remove event that comes without the ID_*
-- properties
local usb_known = {} -- DEVPATH -> name

local function on_usb_event(props)
  -- one physical device is one usb_device plus an event per interface
  if props.SUBSYSTEM ~= 'usb' or props.DEVTYPE ~= 'usb_device' then
    return
  end
  -- TYPE is class/subclass/protocol; class 9 is a hub, which only matters
  -- through the devices behind it
  if (props.TYPE or ''):match('^9/') then
    return
  end

  local path = props.DEVPATH or ''
  if props.ACTION == 'add' then
    local name = usb_name(props) or 'USB device'
    usb_known[path] = name
    announce('usb', 'add', name)
  elseif props.ACTION == 'remove' then
    local name = usb_known[path] or usb_name(props) or 'USB device'
    usb_known[path] = nil
    announce('usb', 'remove', name)
  end
end

local function start_usb()
  -- --property prints each event as KEY=value lines closed by an empty line
  local event = {}
  follow('udevadm', { 'udevadm', 'monitor', '--udev', '--property', '--subsystem-match=usb/usb_device' }, function(line)
    local key, value = line:match('^([%u%d_]+)=(.*)$')
    if key then
      event[key] = value
    elseif line == '' then
      if event.ACTION then
        on_usb_event(event)
      end
      event = {}
    end
  end)
end

-- }}}

-- {{{ audio

-- pactl is translated, the parsers below match the untranslated output
local PACTL = { 'env', 'LC_ALL=C', 'pactl' }

local function pactl(...) return gears.table.join(PACTL, { ... }) end

-- A card is gone by the time its remove event arrives, so the names are kept
-- from the last listing.
local cards = {} -- card index (string) -> description

local function refresh_cards(done)
  awful.spawn.easy_async(pactl('list', 'cards'), function(out)
    local found, id, described = {}, nil, false
    for line in out:gmatch('[^\n]+') do
      local index = line:match('^Card #(%d+)')
      if index then
        id, described = index, false
      elseif id then
        local name = line:match('^%s+Name: (.+)$')
        local description = not described and line:match('device%.description = "(.-)"')
        if description then
          found[id], described = description, true
        elseif name and not found[id] then
          found[id] = name
        end
      end
    end
    cards = found
    if done then
      done()
    end
  end)
end

local function start_audio()
  follow('pactl', pactl('subscribe'), function(line)
    local action, id = line:match("^Event '(%a+)' on card #(%d+)")
    if action == 'new' then
      refresh_cards(function() announce('audio', 'add', cards[id] or 'Audio device') end)
    elseif action == 'remove' then
      announce('audio', 'remove', cards[id] or 'Audio device')
      cards[id] = nil
    end
  end, refresh_cards)
end

-- }}}

watch_sleep()
start_usb()
if AUDIO then
  start_audio()
end
