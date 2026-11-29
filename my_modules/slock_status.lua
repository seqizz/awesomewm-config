-- Feeds the slock status row through two root window properties: the names of
-- applications that sent a notification, and the playing track. slock runs
-- under another uid once it has dropped privileges and cannot reach the
-- session bus, but it already holds an X connection, so the root window is
-- the one channel it can read.
local naughty = require('naughty')

local APPS_PROP = '_SLOCK_NOTIFY'
local SONG_PROP = '_SLOCK_NOWPLAYING'
-- slock shows at most this many applications
local MAX_APPS = 8

-- senders whose notifications say nothing about something waiting for the
-- operator (matched against the lowercased application name)
local IGNORE_APPS = {
  pasystray = true,
  blueman = true,
}

awesome.register_xproperty(APPS_PROP, 'string')
awesome.register_xproperty(SONG_PROP, 'string')

-- newlines separate entries in the application list, and slock draws a single
-- line of text
local function clean(s)
  return (tostring(s or ''):gsub('%c', ' '))
end

-- slock deletes the property when it locks, so the list is read back on every
-- notification: whatever is in it arrived since the last lock started.
local function add_app(app)
  local current = awesome.get_xproperty(APPS_PROP) or ''
  local count = 0
  for name in current:gmatch('[^\n]+') do
    if name == app then
      return
    end
    count = count + 1
  end
  if count >= MAX_APPS then
    return
  end
  awesome.set_xproperty(APPS_PROP, current == '' and app or (current .. '\n' .. app))
end

naughty.connect_signal('added', function(n)
  -- only notifications delivered over dbus come from applications; lain
  -- popups and the config's own toasts carry no freedesktop hints
  if not (n._private and n._private.freedesktop_hints) then
    return
  end
  local app = clean(n.app_name)
  if app:match('^%s*$') or IGNORE_APPS[app:lower()] then
    return
  end
  add_app(app)
end)

local published_song = nil

local function set_song(text)
  if text == published_song then
    return
  end
  published_song = text
  awesome.set_xproperty(SONG_PROP, text)
end

awesome.connect_signal('widget::mpris::update', function(info)
  if info.status ~= 'Playing' then
    set_song('')
    return
  end
  local title = clean(info.title)
  local artist = clean(info.artist)
  if artist ~= '' and title ~= '' then
    set_song(artist .. ' - ' .. title)
  else
    set_song(title)
  end
end)

awesome.connect_signal('widget::mpris::visible', function(v)
  if not v then
    set_song('')
  end
end)

-- a track left over from before a restart would otherwise stay on the lock
-- screen until the player reports its next change
set_song('')
