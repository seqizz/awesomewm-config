-- Unified on-screen display for volume, brightness, mute and media state, plus
-- the window manager's own one-line confirmations (osd.toast).
--
-- One popup serves every event type: content, accent color and width change per
-- mode. The previous split (a transparent slider popup plus a rotated textbox
-- popup) meant every handler had to remember to hide the other one, and a media
-- press landing on top of a volume press left both fighting for the same corner.
--
-- Accent colors stay per mode on purpose: gold for sound, blue for brightness,
-- red for mute, bright gold for media. The mode is readable before the text is.

local awful = require('awful')
local beautiful = require('beautiful')
local gears = require('gears')
local naughty = require('naughty')
local notification_history = require('my_modules/notification_history')
local wibox = require('wibox')
local dpi = beautiful.xresources.apply_dpi
local helpers = require('my_modules/geo_helpers')

local osd = {}

-- rubato is symlinked under ~/.local/awesome-rubato and found through the
-- package.path rc.lua sets up for lain. The name must stay dot-separated:
-- rubato derives the prefix for its own submodules from whatever it was
-- required as, so the slash form used elsewhere in this config leaves it
-- looking for a top-level `rubato.timed`. Animation is optional, without the
-- module the OSD snaps into place instead of sliding.
local rubato = nil
for _, name in ipairs({ 'rubato', 'my_modules.rubato' }) do
  local ok, mod = pcall(require, name)
  if ok then
    rubato = mod
    break
  end
end

-- Tracing of what show() decided and what the popup really became. Gated on the
-- global printmore master switch only: one line per OSD is far too loud to want
-- a module-local flag that can be left on by accident.
local function dbg(msg)
  if printmore then
    debug_print('[osd] ' .. msg, true)
  end
end

-- Animation failures are reported regardless of printmore. Errors raised from
-- rubato's glib tick never reach awesome's debug::error handler (lgi prints them
-- to stderr and kills the source), so they surface here as a persistent
-- notification that is also kept in the notification history.
local REPORT_ANIM_ERRORS = true

local function report_anim_error(title, text)
  dbg(title .. ': ' .. text)
  if not REPORT_ANIM_ERRORS then
    return
  end
  naughty.notification({
    urgency = 'critical',
    timeout = 0,
    app_name = notification_history.internal_app,
    title = '[osd] ' .. title,
    text = text,
  })
end

-- Subscribers run inside rubato's tick callback, where an uncaught error
-- silently stops every tween. Catching it keeps the clock alive and reports the
-- traceback. One report per subscriber, since the tick repeats at 60Hz.
local function guarded(name, fn)
  local reported = false
  return function(pos)
    local ok, err = xpcall(fn, debug.traceback, pos)
    if not ok and not reported then
      reported = true
      report_anim_error('error in ' .. name .. ' tween', tostring(err))
    end
  end
end

local ANIM = 0.2 -- slide/fade duration, same both directions
local BAR_ANIM = 0.28 -- bar fill trails the popup slightly, reads as weight
local TIMEOUT = 1.8 -- on-screen time after the last event
local TOAST_TIMEOUT = 2.5 -- toasts carry a sentence, not a level: reading time
local SLIDE = dpi(40) -- travel distance on show/hide

local MARGIN_TOP = dpi(100)
local MARGIN_RIGHT = dpi(5)
local NOTIFICATION_GAP = dpi(8)
local PAD = dpi(10)

local WIDTH_LEVEL = dpi(56)
local WIDTH_MEDIA = dpi(320)
local WIDTH_CARD = dpi(170) -- short one-line cards (mic state)
local WIDTH_TOAST = dpi(400)
local BAR_LEN = dpi(250)
local BAR_THICK = dpi(20)

-- Longest line the media card shows before cutting; the card width is fixed, so
-- this is a character budget rather than a pixel one.
local MEDIA_TITLE_CHARS = 28
local MEDIA_SUB_CHARS = 36
local TOAST_TITLE_CHARS = 40
local TOAST_SUB_CHARS = 50

-- Nerd Font glyphs live in the private use area. Building them from codepoints
-- keeps this file readable in an editor without the font, and avoids \u{}
-- escapes (Lua 5.3+ only, awesome is also built against LuaJIT in places).
local function pua(cp)
  return string.char(0xe0 + math.floor(cp / 0x1000), 0x80 + math.floor(cp % 0x1000 / 0x40), 0x80 + cp % 0x40)
end

local GLYPH = {
  volume_high = pua(0xf028), -- nf-fa-volume_up
  volume_mid = pua(0xf027), -- nf-fa-volume_down
  volume_off = pua(0xf026), -- nf-fa-volume_off
  headphones = pua(0xf025), -- nf-fa-headphones
  bluetooth = pua(0xf293), -- nf-fa-bluetooth
  display = pua(0xf108), -- nf-fa-desktop (HDMI sink)
  usb = pua(0xf287), -- nf-fa-usb
  brightness = pua(0xf185), -- nf-fa-sun_o
  play = pua(0xf04b), -- nf-fa-play
  pause = pua(0xf04c), -- nf-fa-pause
  stop = pua(0xf04d), -- nf-fa-stop
  music = pua(0xf001), -- nf-fa-music
  next = pua(0xf051), -- nf-fa-step_forward
  previous = pua(0xf048), -- nf-fa-step_backward
  mic = pua(0xf130), -- nf-fa-microphone
  mic_off = pua(0xf131), -- nf-fa-microphone_slash
  info = pua(0xf05a), -- nf-fa-info_circle
  warning = pua(0xf071), -- nf-fa-exclamation_triangle
  pin = pua(0xf08d), -- nf-fa-thumb_tack
  split = pua(0xf0db), -- nf-fa-columns
  launch = pua(0xf135), -- nf-fa-rocket
  tag = pua(0xf02b), -- nf-fa-tag
  nixos = pua(0xf313), -- nf-linux-nixos
}

local ACCENT = {
  volume = beautiful.slider_sound_fg,
  brightness = beautiful.slider_brightness_fg,
  mute = beautiful.osd_mute_fg or beautiful.warning_bg,
  media = beautiful.osd_media_fg or beautiful.fg_normal_alt,
  info = beautiful.osd_info_fg or beautiful.fg_normal,
  warn = beautiful.osd_mute_fg or beautiful.warning_bg,
}

-- {{{ small helpers

local function pango_escape(s)
  s = tostring(s or '')
  s = s:gsub('&', '&amp;')
  s = s:gsub('<', '&lt;')
  s = s:gsub('>', '&gt;')
  return s
end

-- Truncate by codepoint, not by byte: track titles are full of non-ASCII and a
-- byte-wise cut splits a sequence into something pango refuses to render. Same
-- lead-byte walk the notification history uses.
local function truncate(s, limit)
  s = tostring(s or '')

  local count, i = 0, 1
  while i <= #s do
    local b = s:byte(i)
    local width = (b < 0x80 and 1) or (b < 0xE0 and 2) or (b < 0xF0 and 3) or 4
    count = count + 1
    if count > limit then
      return s:sub(1, i - 1) .. '…'
    end
    i = i + width
  end

  return s
end

local function span(text, color, font)
  return string.format('<span foreground="%s" font_desc="%s">%s</span>', color, font, pango_escape(text))
end

-- }}}

-- {{{ widgets

local function textbox(font, align)
  return wibox.widget({
    widget = wibox.widget.textbox,
    align = align or 'center',
    valign = 'center',
    font = font,
  })
end

-- Center a textbox on what its glyph actually paints. Nerd Font icons are
-- wider than the monospace cell they advance by and overhang it to the right,
-- so pango's own centering, which works on the cell, leaves the icon off
-- center against anything else in the column. The distance between the two
-- centers does not depend on the width the layout is given.
local function center_on_ink(tb)
  local draw = tb.draw
  tb.draw = function(self, context, cr, width, height)
    local ink, logical = self._private.layout:get_pixel_extents()
    cr:translate((logical.x + logical.width / 2) - (ink.x + ink.width / 2), 0)
    draw(self, context, cr, width, height)
  end
  return tb
end

local level_icon = center_on_ink(textbox(beautiful.font_name .. ' 16'))
local level_value = textbox(beautiful.font_small)

local bar = wibox.widget({
  max_value = 100,
  value = 0,
  background_color = beautiful.slider_bg .. '40',
  color = ACCENT.volume,
  shape = gears.shape.rounded_bar,
  bar_shape = gears.shape.rounded_bar,
  widget = wibox.widget.progressbar,
})

local bar_rotated = wibox.widget({
  bar,
  forced_height = BAR_LEN,
  forced_width = BAR_THICK,
  direction = 'east',
  layout = wibox.container.rotate,
})

local level_layout = wibox.widget({
  {
    level_icon,
    wibox.container.place(bar_rotated, 'center', 'center'),
    level_value,
    spacing = dpi(8),
    layout = wibox.layout.fixed.vertical,
  },
  margins = PAD,
  widget = wibox.container.margin,
})

local media_icon = textbox(beautiful.font_name .. ' 20')
local media_title = textbox(beautiful.font, 'left')
local media_sub = textbox(beautiful.font_small, 'left')

local media_layout = wibox.widget({
  {
    media_icon,
    {
      media_title,
      media_sub,
      spacing = dpi(2),
      layout = wibox.layout.fixed.vertical,
    },
    spacing = dpi(10),
    layout = wibox.layout.fixed.horizontal,
  },
  margins = dpi(12),
  widget = wibox.container.margin,
})

local popup = awful.popup({
  widget = level_layout,
  visible = false,
  ontop = true,
  bg = beautiful.osd_bg or (beautiful.bg_normal .. 'd8'),
  border_width = dpi(1),
  border_color = ACCENT.volume,
  shape = helpers.rrect(beautiful.border_radius),
  -- No `placement` property on purpose: geometry is driven by the animation
  -- below. awful.popup only re-runs a placement callback after a redraw, so a
  -- placed popup revived on another screen first paints at its old coordinates
  -- and visibly jumps.
})

-- }}}

-- {{{ animation

local anchor_x, anchor_y = 0, 0 -- where the popup rests while visible
local last_screen = nil -- screen the popup was last placed on
local notification_bottom = setmetatable({}, { __mode = 'k' })
local shown = false
local hide_timer, hide_done_timer

-- Bumped by every paint. Async work that finishes after a newer event has
-- already drawn must not repaint with the value it captured when it started.
local paint_seq = 0

local function set_x(v) popup.x = math.floor(v + 0.5) end

local x_anim, fade_anim, bar_anim
if rubato then
  x_anim = rubato.timed({
    duration = ANIM,
    easing = rubato.easing.quadratic,
    subscribed = guarded('x', set_x),
  })
  fade_anim = rubato.timed({
    duration = ANIM,
    easing = rubato.easing.linear,
    subscribed = guarded('fade', function(pos) popup.opacity = pos end),
  })
  bar_anim = rubato.timed({
    duration = BAR_ANIM,
    easing = rubato.easing.quadratic,
    subscribed = guarded('bar', function(pos) bar.value = pos end),
  })
end

-- rubato's frame clock is a glib timeout that returns true forever: the first
-- animation of the session starts a 60Hz wakeup that then never stops, which is
-- not something a laptop should pay for an OSD that shows up for a second. The
-- sources are dropped once every tween in the manager has landed, and rubato
-- recreates them by itself on the next set(). Checking *all* timeds (not just
-- ours) keeps this honest if another module starts using rubato later.
local lgi_ok, lgi = pcall(require, 'lgi')

local function rubato_release_clock()
  if not rubato or not lgi_ok or not RUBATO_TIMEOUTS then
    return
  end

  for _, timed in pairs(RUBATO_MANAGER.timeds) do
    if timed.pos ~= timed.target then
      return
    end
  end

  for _, bucket in ipairs(RUBATO_TIMEOUTS) do
    for rate, source in pairs(bucket) do
      lgi.GLib.source_remove(source)
      bucket[rate] = nil
    end
  end
end

-- rubato starts a new frame clock only when its bucket has no source for that
-- rate. If the glib source dies without rubato noticing (an error raised inside
-- the tick callback makes lgi return false, so glib drops the source), the stale
-- id stays in the bucket and every tween freezes until awesome restarts. Drop
-- dead ids so rubato re-arms, and re-target the tweens that were stranded
-- mid-flight so they get a set() call that starts the new clock.
local function rubato_revive_clock()
  if not rubato or not lgi_ok or not RUBATO_TIMEOUTS then
    return
  end

  local ctx = lgi.GLib.MainContext.default()
  local revived = false
  for _, bucket in ipairs(RUBATO_TIMEOUTS) do
    for rate, source in pairs(bucket) do
      if not ctx:find_source_by_id(source) then
        report_anim_error(
          'rubato clock died',
          string.format(
            'source %s@%sHz vanished while still registered; re-armed. Cause is in the X session log (lgi callback error).',
            tostring(source),
            tostring(rate)
          )
        )
        bucket[rate] = nil
        revived = true
      end
    end
  end

  if revived then
    for _, timed in pairs(RUBATO_MANAGER.timeds) do
      if timed.pos ~= timed.target then
        timed.target = timed.target
      end
    end
  end
end

-- Jump without interpolating: used when the OSD reappears on a different screen,
-- where sliding would mean flying across the desktop.
-- abort() rewinds the tween to time 0 and clears its slope, a state rubato's
-- frame clock still counts as running: the next tick does arithmetic on the nil
-- slope, the error kills the glib source and every tween freezes. Marking the
-- tween as landed (time == duration) makes the tick skip it until the next
-- target, which resets time and slope itself.
local function jump(anim, pos)
  anim.pos = pos
  anim:abort() -- fires the subscriber once, so the popup follows
  anim._time = anim.duration
end

local function snap(x, opacity)
  if x_anim then
    jump(x_anim, x)
    jump(fade_anim, opacity)
  else
    set_x(x)
    popup.opacity = opacity
  end
end

local function animate_in()
  if x_anim then
    x_anim.target = anchor_x
    fade_anim.target = 1
  else
    snap(anchor_x, 1)
  end
end

local function animate_out()
  if x_anim then
    x_anim.target = anchor_x + SLIDE
    fade_anim.target = 0
  end
end

function osd.hide()
  if not shown then
    return
  end
  shown = false

  if hide_timer then
    hide_timer:stop()
  end

  animate_out()

  -- Opacity needs a compositor; the slide carries the animation on its own when
  -- there is none. Either way the popup is only really gone once the tween is.
  if hide_done_timer then
    hide_done_timer:stop()
  end
  hide_done_timer = gears.timer.start_new(rubato and ANIM or 0.01, function()
    hide_done_timer = nil
    popup.visible = false

    -- a hair after the slowest tween (the bar) can possibly still be running
    gears.timer.start_new(BAR_ANIM, function()
      rubato_release_clock()
      return false
    end)

    return false
  end)
end

-- }}}

-- {{{ audio sink detection

-- Asking pactl on every volume keypress would fork twice per repeat, so the
-- answer is cached. Short TTL because the interesting case (plugging headphones
-- in) is exactly when it goes stale.
local SINK_TTL = 5
local sink_glyph, sink_stamp = nil, 0

-- Only one dump may be in flight: a held-down volume key would otherwise fork a
-- shell per repeat for an answer that cannot change in between. Everyone who
-- asked while it ran is answered from the single result.
local sink_inflight = false
local sink_waiters = {}

-- Level the volume OSD last painted. The mute card needs a number and cannot
-- read it back off `bar`: that widget is shared with brightness, and after an
-- output switch it still holds the previous sink's volume.
local last_volume = nil

-- Default sink first, then just the Name/Active Port lines of every sink, so
-- the port of the default one can be looked up without parsing the whole dump.
-- Level-1 long bracket is mandatory: the grep pattern contains '[[:space:]]',
-- whose ']]' would close a plain [[ ]] string mid-command.
local SINK_CMD = [=[
d=$(pactl get-default-sink 2>/dev/null) || exit 0
printf 'DEFAULT %s\n' "$d"
pactl list sinks 2>/dev/null | grep -E '^[[:space:]]*(Name|Active Port):'
]=]

local function classify_sink(name, port)
  name, port = (name or ''):lower(), (port or ''):lower()

  -- Port wins over sink name: the same analog sink is speakers or headphones
  -- depending on which jack is live.
  if port:match('headphone') or port:match('headset') or name:match('headphone') then
    return GLYPH.headphones
  elseif name:match('bluez') then
    return GLYPH.bluetooth
  elseif port:match('hdmi') or name:match('hdmi') or port:match('displayport') then
    return GLYPH.display
  elseif name:match('usb') then
    return GLYPH.usb
  end

  return nil -- plain speakers: caller picks a glyph by volume level instead
end

local function refresh_sink(callback)
  if callback then
    table.insert(sink_waiters, callback)
  end

  if sink_inflight then
    return
  end
  sink_inflight = true

  awful.spawn.easy_async_with_shell(SINK_CMD, function(out)
    local default, name, port = nil, nil, nil

    for line in (out or ''):gmatch('[^\n]+') do
      local d = line:match('^DEFAULT%s+(.+)$')
      if d then
        default = d
      else
        local n = line:match('^%s*Name:%s*(%S+)')
        if n then
          name = n
        else
          local p = line:match('^%s*Active Port:%s*(%S+)')
          -- Active Port follows its own sink's Name in the dump
          if p and name == default then
            port = p
          end
        end
      end
    end

    sink_glyph = classify_sink(default, port)
    sink_stamp = os.time()
    sink_inflight = false

    local waiters = sink_waiters
    sink_waiters = {}
    for _, cb in ipairs(waiters) do
      cb()
    end
  end)
end

-- Hook for a sink switcher running inside awesome: drops the cached icon at the
-- moment of the switch instead of one OSD later. Nothing calls it right now,
-- the switchers in use (rofi-pulse-select, pavucontrol) are separate processes
-- and cannot. That case is covered by osd.volume re-reading the sink whenever
-- the popup comes up fresh, at the cost of a frame on the old icon.
function osd.invalidate_sink() sink_stamp = 0 end

local function volume_glyph(value)
  if sink_glyph then
    return sink_glyph
  elseif value <= 0 then
    return GLYPH.volume_off
  elseif value < 50 then
    return GLYPH.volume_mid
  end

  return GLYPH.volume_high
end

-- }}}

-- {{{ show

-- A fake screen covers half of a split ultrawide, so anchoring to the focused
-- screen's right edge drops the OSD in the middle of the physical panel, right
-- where the seam is. Anchor to the whole panel instead and hand the popup to
-- the half that owns its right edge. Both helpers are rc_functions globals and
-- are absent on somewm, where there are no fake screens to correct for anyway.
local function osd_target(s)
  if type(panel_right_screen) ~= 'function' or type(monitor_geometry) ~= 'function' then
    return s, s.geometry
  end

  local ok, geo = pcall(monitor_geometry, s)
  if not ok or not geo then
    return s, s.geometry
  end

  return panel_right_screen(s), geo
end

local function anchor_y_for(s, geo)
  local y = geo.y + MARGIN_TOP
  local bottom = notification_bottom[s]

  if bottom and bottom + NOTIFICATION_GAP > y then
    y = bottom + NOTIFICATION_GAP
  end

  return y
end

-- Naughty notifications use the same top-right corner. Keep the OSD below
-- their stack while both are visible, then return to its normal position when
-- the last notification closes. The notification module owns the stack
-- geometry; this API only reserves its bottom edge on the relevant screen.
function osd.set_notification_bottom(screen, bottom)
  if not screen then
    return
  end

  local old = notification_bottom[screen]
  if old == bottom then
    return
  end

  notification_bottom[screen] = bottom

  if shown and last_screen == screen then
    local _, geo = osd_target(screen)
    anchor_y = anchor_y_for(screen, geo)
    popup.y = anchor_y
  end
end

-- awful.popup resolves its width as min(max(fit, minimum_width), maximum_width),
-- so the two bounds must never be crossed while they are being moved: growing
-- the popup (the narrow level bar to the wide media card) with minimum first
-- leaves min > max, and the widget that gets assigned next is laid out against
-- the stale, far smaller maximum.
local function apply_width(width)
  if width >= (popup.maximum_width or 0) then
    popup.maximum_width = width
    popup.minimum_width = width
  else
    popup.minimum_width = width
    popup.maximum_width = width
  end
end

-- opts.accent overrides the mode's color, opts.timeout its on-screen time.
local function show(mode, width, widget, opts)
  opts = opts or {}
  local s, geo = osd_target(awful.screen.focused())
  local new_anchor_x = geo.x + geo.width - width - MARGIN_RIGHT

  rubato_revive_clock()
  paint_seq = paint_seq + 1

  -- bounds before content: the widget is laid out the moment it is assigned
  apply_width(width)
  popup.widget = widget
  popup.border_color = opts.accent or ACCENT[mode] or ACCENT.volume

  -- Tracked here rather than read back from the popup: the anchor also moves
  -- when the mode changes, since each mode has its own width.
  local moved = last_screen ~= s or anchor_x ~= new_anchor_x
  last_screen = s
  anchor_x = new_anchor_x
  anchor_y = anchor_y_for(s, geo)

  if hide_done_timer then
    hide_done_timer:stop()
    hide_done_timer = nil
  end

  if not shown then
    popup.screen = s
    popup.y = anchor_y
    snap(anchor_x + SLIDE, 0) -- start off to the right, then slide in
    popup.visible = true
    shown = true
    animate_in()
  else
    popup.y = anchor_y
    if moved then
      popup.screen = s
      snap(anchor_x, 1) -- different screen: no cross-desktop flight
    end
  end

  if hide_timer then
    hide_timer:stop()
  end
  hide_timer = gears.timer.start_new(opts.timeout or TIMEOUT, function()
    hide_timer = nil
    osd.hide()
    return false
  end)

  -- The fade runs on rubato's own frame clock, which this module releases when
  -- idle; a popup that is mapped but still fully transparent is invisible while
  -- picom keeps blurring behind it, which looks like the OSD vanished. Check
  -- once the animation should be over and force the end state if it is not
  -- there, loudly enough to find out why.
  gears.timer.start_new(ANIM + 0.1, function()
    if shown and popup.opacity < 1 then
      dbg(string.format('fade stalled at %.2f, forcing', popup.opacity))
      snap(anchor_x, 1)
    end

    dbg(
      string.format(
        'mode=%s want_w=%d geo=%dx%d+%d+%d opacity=%.2f visible=%s bar=%.1f/%s clock=%s',
        mode,
        width,
        popup.width,
        popup.height,
        popup.x,
        popup.y,
        popup.opacity,
        tostring(popup.visible),
        bar.value,
        bar_anim and tostring(bar_anim.target) or 'no-anim',
        RUBATO_TIMEOUTS and tostring(next(RUBATO_TIMEOUTS[1])) or 'none'
      )
    )

    return false
  end)
end

-- value: 0..100 (or beyond for boosted volume)
-- mode:  'volume' | 'brightness' | 'mute'
local function show_level(mode, value, glyph, label)
  local accent = ACCENT[mode] or ACCENT.volume

  level_icon.markup = span(glyph, accent, beautiful.font_name .. ' 16')
  level_value.markup = span(label, accent, beautiful.font_small)

  -- Boost: the bar is already full at 100, so the overflow is shown by growing
  -- the bar past its normal length (and turning it red) rather than by a value
  -- the progressbar would clamp away anyway.
  if value > 100 then
    bar_rotated.forced_height = BAR_LEN + dpi(value - 100)
    bar.color = ACCENT.mute
  else
    bar_rotated.forced_height = BAR_LEN
    bar.color = accent
  end

  local target = math.min(value, 100)
  rubato_revive_clock() -- before the target: set() on a dead clock is lost
  if bar_anim then
    bar_anim.target = target
  else
    bar.value = target
  end

  show(mode, WIDTH_LEVEL, level_layout)
end

function osd.volume(value)
  -- rounded here: the brightness path hands over a float and '%d' on a
  -- non-integer is an error in Lua 5.3+
  value = math.floor((tonumber(value) or 0) + 0.5)
  last_volume = value

  local painted_glyph

  local function paint()
    painted_glyph = volume_glyph(value)
    show_level('volume', value, painted_glyph, string.format('%d%%', value))
  end

  -- Read before painting: a popup that is not up yet is the head of a burst,
  -- and that is exactly when the output may have been switched behind our back
  -- by something that cannot invalidate the cache. Key repeats inside one burst
  -- keep hitting the cache, so this still costs one pactl dump per burst.
  local stale = not shown or os.time() - sink_stamp > SINK_TTL

  paint()

  if stale then
    local seq = paint_seq
    refresh_sink(function()
      -- Two reasons not to repaint: a newer keypress already drew (this closure
      -- holds the level from when it was armed and would drag the bar
      -- backwards), or the dump agreed with the icon already on screen. The
      -- second matters because a repaint reassigns popup.widget, which rebuilds
      -- the widget hierarchy underneath a bar tween that is still running.
      if shown and seq == paint_seq and volume_glyph(value) ~= painted_glyph then
        paint()
      end
    end)
  end
end

-- value is the level to keep showing behind the mute state. Callers read it in
-- the same pamixer call that reports the mute flag; last_volume only covers a
-- mute arriving before any volume OSD this session.
function osd.mute(value)
  -- Bar keeps the level, red: mute says nothing about it, and blanking it would
  -- read as "volume went to zero".
  value = tonumber(value) or last_volume or 0
  last_volume = value

  show_level('mute', value, GLYPH.volume_off, 'muted')
end

function osd.brightness(value)
  value = math.floor((tonumber(value) or 0) + 0.5)
  show_level('brightness', value, GLYPH.brightness, string.format('%d%%', value))
end

-- Icon + one or two lines of text, no bar. Used by anything whose state is not
-- a level: media transport, the mic toggle and toasts.
-- opts: accent/timeout as in show(), title_chars/sub_chars for cards wider than
-- the media one, whose character budgets are the default.
local function show_card(mode, glyph, line1, line2, width, opts)
  opts = opts or {}
  local accent = opts.accent or ACCENT[mode] or ACCENT.media

  media_icon.markup = span(glyph, accent, beautiful.font_name .. ' 20')
  media_title.markup = span(truncate(line1, opts.title_chars or MEDIA_TITLE_CHARS), accent, beautiful.font)

  -- an empty second textbox still claims a line, so drop it instead
  media_sub.visible = line2 ~= nil and line2 ~= ''
  if media_sub.visible then
    media_sub.markup =
      span(truncate(line2, opts.sub_chars or MEDIA_SUB_CHARS), beautiful.fg_normal, beautiful.font_small)
  end

  show(mode, width or WIDTH_MEDIA, media_layout, opts)
end

-- One-line confirmation of something the window manager itself just did
-- (sticky toggled, client suspended, split ratio changed). These are not
-- notifications: nothing can be clicked, nothing is worth re-reading, and a
-- newer one replacing an older one is the wanted behavior, which is exactly
-- what the single OSD slot gives and a naughty stack does not.
--
-- opts.icon    key into GLYPH, defaults to the info circle
-- opts.sub     second, dimmer line
-- opts.mode    'info' (default) or 'warn' for "that did not work"
-- opts.accent  explicit color, for callers with a color of their own
-- opts.timeout seconds on screen
function osd.toast(text, opts)
  opts = opts or {}
  local mode = opts.mode or 'info'

  show_card(
    mode,
    GLYPH[opts.icon] or (mode == 'warn' and GLYPH.warning or GLYPH.info),
    text,
    opts.sub,
    WIDTH_TOAST,
    {
      accent = opts.accent,
      timeout = opts.timeout or TOAST_TIMEOUT,
      title_chars = TOAST_TITLE_CHARS,
      sub_chars = TOAST_SUB_CHARS,
    }
  )
end

-- Mic state is tracked by hand in rc_fn_actions (the headset mutes in hardware,
-- PipeWire never sees it), so this is a plain acknowledgement of a keypress.
function osd.mic(muted)
  show_card(
    muted and 'mute' or 'volume',
    muted and GLYPH.mic_off or GLYPH.mic,
    muted and 'Mic muted' or 'Mic live',
    nil,
    WIDTH_CARD
  )
end

-- Immediate acknowledgement of a transport keypress, shown before the player
-- has said anything. MPRIS metadata for a skip lands hundreds of milliseconds
-- later (Spotify answers it over the network), and the only track known at
-- press time is the one being skipped away from, so the card names the action
-- instead. osd.media() overwrites it as soon as the real metadata arrives.
local MEDIA_ACTION = {
  next = { GLYPH.next, 'Next' },
  previous = { GLYPH.previous, 'Previous' },
  pausetoggle = { GLYPH.music, 'Play / Pause' },
  stop = { GLYPH.stop, 'Stop' },
}

function osd.media_action(direction)
  local action = MEDIA_ACTION[direction]
  if not action then
    return
  end

  show_card('media', action[1], action[2])
end

-- info comes straight from the mpris follower: { status, player, title, artist }
function osd.media(info)
  info = info or {}
  local status = info.status or ''

  local glyph, label = GLYPH.music, status
  if status == 'Playing' then
    glyph, label = GLYPH.play, 'Playing'
  elseif status == 'Paused' then
    glyph, label = GLYPH.pause, 'Paused'
  elseif status == 'Stopped' then
    glyph, label = GLYPH.stop, 'Stopped'
  elseif status == '' then
    glyph, label = GLYPH.stop, 'No player'
  end

  local title = (info.title ~= '' and info.title) or nil
  local artist = (info.artist ~= '' and info.artist) or info.player

  -- With a title present the status word moves down to the second line, so the
  -- card always says what just happened without eating the title's row.
  local line2 = label
  if title and artist then
    line2 = label .. ' · ' .. artist
  end

  show_card('media', glyph, title or label, title and line2 or artist)
end

-- }}}

return osd
