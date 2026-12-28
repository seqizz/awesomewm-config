pcall(require, "luarocks.loader")

-- Third-party lua libs live symlinked under ~/.local as awesome-<name>, so
-- require('lain') finds ~/.local/awesome-lain/init.lua and require('rubato')
-- finds ~/.local/awesome-rubato/init.lua. Keeping them out of the config tree
-- means nothing here has to be vendored or gitignored.
local vendor_base = os.getenv("HOME") .. "/.local"
package.path = package.path .. ";" .. vendor_base .. "/awesome-?.lua;" .. vendor_base .. "/awesome-?/init.lua"

-- Modifier aliases. Global and set before any require, since modules build
-- key and button bindings with them at load time.
win = 'Mod4'
alt = 'Mod1'
ctrl = 'Control'

local gears = require("gears")
local awful = require("awful")
require("awful.autofocus")
local wibox = require("wibox")
local menubar = require("menubar")
local beautiful = require("beautiful")
local my_theme = require('my_modules/my_theme')
local naughty = require("naughty")
local my_utils = require('my_modules/my_utils')

-- Get config and cache paths dynamically
local config_path = gears.filesystem.get_configuration_dir()
local cache_path = gears.filesystem.get_cache_dir()

-- some fancy functions I'm using
-- Loaded ahead of the widget modules, which call its globals (debug_print and
-- friends) while they are being required.
dofile(config_path .. "my_modules/rc_functions.lua")

local lain = require("lain")
local capslock = require("my_modules/capslock")
local mpris = require("my_modules/mpris")
local mpris_lyrics = require("my_modules/mpris_lyrics")
local nextthing = require("my_modules/nextthing")
local psi_widget = require("my_modules/psi")
local rotate_widget = require("my_modules/rotatescreen")
local touch_widget = require("my_modules/touchscreen")
local autolock_widget = require("my_modules/autolock")
local dynamic_separator = require("my_modules/dynamic_separator")
local notification_history = require("my_modules/notification_history")
-- Publishes notification senders and the playing track for the slock status row.
require("my_modules/slock_status")
-- OSD toasts for USB devices (and optionally audio cards) plugged or unplugged.
require("my_modules/hotplug")
-- Floating-window movement guide: F10 shows Move/Expand/Shrink hints around the
-- focused floating client. Exposes a global `movement_guide` for move_or_expand.
require("my_modules/movement_guide")
-- local keyboard_widget = require("my_modules/keyboard")
local helpers = require("my_modules/geo_helpers")
local edid = require('my_modules/edid')
local nixos_profile = require('my_modules/profile')
local dpi = require('beautiful').xresources.apply_dpi
local hostname_fh = io.popen("uname -n")
hostname = hostname_fh:read('*l')
hostname_fh:close()
-- wezterm mux socket path; needed when spawning wezterm CLI from outside a wezterm pane
wezterm_sock = os.getenv("WEZTERM_UNIX_SOCKET") or (os.getenv("HOME") .. "/.wezterm.sock")

-- debug stuff if needed
-- global (not local) so required modules can honor it as a master debug switch
printmore = false

-- my theme
beautiful.init(config_path .. "my_modules/my_theme.lua")

-- WezTerm emits its toasts (e.g. the snippet-capture feedback) at critical
-- urgency, which would give them the red critical accent and no expiry.
-- Demote just wezterm's notifications to normal urgency with a real timeout;
-- my_modules/notifications.lua picks the colors from the urgency.
local ruled = require('ruled')
ruled.notification.connect_signal('request::rules', function()
  ruled.notification.append_rule {
    rule       = { app_name = 'wezterm' },
    properties = {
      timeout = 4,
      urgency = 'normal',
    },
  }
end)

-- print errors as naughty notifications
dofile(config_path .. "my_modules/rc_errorhandling.lua")

-- define tags at the beginning
dofile(config_path .. "my_modules/rc_tags.lua")

-- stuff related to volume/brightness OSD notifications
dofile(config_path .. "my_modules/rc_fn_actions.lua")

-- naughty popups drawn in the OSD's style
require("my_modules/notifications")

-- stuff including usernames etc
if gears.filesystem.file_readable(config_path .. "my_modules/secret.lua") then
  dofile(config_path .. "my_modules/secret.lua")
end

-- @Reference: disable notification system
-- package.loaded["naughty.dbus"] = {}

clientkeys = gears.table.join(
-- Increase/decrease windows sizes on tiled layout: Win + asdf
awful.key({ win                }, "d",      function ()  awful.tag.incmwfact( 0.01)  end),
awful.key({ win                }, "a",      function ()  awful.tag.incmwfact(-0.01)  end),
awful.key({ win                }, "s",      function ()  awful.client.incwfact( 0.01)  end),
awful.key({ win                }, "w",      function ()  awful.client.incwfact(-0.01)  end),
-- Quit window: Win + q
awful.key({ win                }, "q",      function (c) c:kill() end),
-- Swap master windows: Win + enter
awful.key({ win                }, "Return", function (c) c:swap(awful.client.getmaster()) end),
-- Movement and focus:
-- Win                + Arrows -> Swap focus between windows
-- Win        + Shift + WASD   -> Move windows to that direction
-- Win + Ctrl         + Arrows -> Expand windows to that direction
-- Win + Ctrl + Shift + Arrows -> Shrink windows from that direction
awful.key({ ctrl, win          }, "Right",  function (c) move_or_expand(c, "expand", "right") end),
awful.key({ win,  "Shift"      }, "a",      function (c) move_or_expand(c, "move", "left") end),
awful.key({ ctrl, win, "Shift" }, "Left",   function (c) move_or_expand(c, "shrink", "left") end),
awful.key({ ctrl, win          }, "Left",   function (c) move_or_expand(c, "expand", "left") end),
awful.key({ ctrl, win, "Shift" }, "Right",  function (c) move_or_expand(c, "shrink", "right") end),
awful.key({ win, "Shift"       }, "d",      function (c) move_or_expand(c, "move", "right") end),
awful.key({ ctrl, win          }, "Down",   function (c) move_or_expand(c, "expand", "down") end),
awful.key({ ctrl, win, "Shift" }, "Up",     function (c) move_or_expand(c, "shrink", "up") end),
awful.key({ ctrl, win          }, "Up",     function (c) move_or_expand(c, "expand", "up") end),
awful.key({ win, "Shift"       }, "s",      function (c) move_or_expand(c, "move", "down") end),
awful.key({ win, "Shift"       }, "w",      function (c) move_or_expand(c, "move", "up") end),
awful.key({ ctrl, win, "Shift" }, "Down",   function (c) move_or_expand(c, "shrink", "down") end),
awful.key({ win                }, "Right",  function (c) switch_focus_without_mouse(c, "right", printmore) end),
awful.key({ win                }, "Left",   function (c) switch_focus_without_mouse(c, "left",  printmore) end),
awful.key({ win                }, "Down",   function (c)
  if c.sticky then
    -- sticky is on top; go back to previous client on the same screen
    local prev = awful.client.focus.history.get(c.screen, 1)
    if prev then client.focus = prev; prev:raise() end
  else
    focus_bydirection_or_wezterm(c, "down")
  end
end),
awful.key({ win                }, "Up",     function (c)
  -- only consider stickies on the same screen
  local has_screen_sticky = false
  for _, sc in ipairs(client.get()) do
    if sc.sticky and sc.screen == c.screen then
      has_screen_sticky = true; break
    end
  end
  if has_screen_sticky then
    awful.client.focus.history.previous()
  else
    focus_bydirection_or_wezterm(c, "up")
  end
end),
-- Minimize window: Win + z
awful.key({ win                }, "z",      function (c) c.minimized = true end),
-- Suspend the window's app with SIGSTOP: Ctrl + Alt + s
awful.key({ ctrl, alt          }, "s",      function (c) suspend_toggle(c) end),
-- Shrink window and make it sticky & on top (e.g. conference call): Ctrl + Alt + w
awful.key({ ctrl, alt          }, "w",      function (c) float_toggle(c) end),
awful.key({ ctrl, alt          }, "f",      function (c) c.fullscreen = not c.fullscreen end),
-- Fullscreen across the whole physical monitor (ignores the fake screen split): Ctrl + Alt + Shift + f
awful.key({ ctrl, alt, "Shift" }, "f",      function (c) real_fullscreen_toggle(c) end),
-- Sticky toggle for window: Ctrl + Alt + Shift + s
awful.key({ ctrl, alt, "Shift" }, "s",      function (c) sticky_toggle(c) end),
-- Hide stickies to the bottom-right corner (toggle) : Win + Esc
awful.key({ win                }, "Escape", function (c) hide_stickies() end),
awful.key({ win                }, "F7",     nil, function (c) resize_screen(c.screen, screens_table, false); update_dynamic_widgets() end),
awful.key({ win                }, "F8",     nil, function (c) resize_screen(c.screen, screens_table, true); update_dynamic_widgets() end)
)

function set_keys_after_screen_new(clientkeys, globalkeys, screens_table, printmore)
  if get_total_screen_count(screens_table) > 1 then
    -- Shortcut for moving window between screens
    clientkeys = gears.table.join(clientkeys,
    awful.key({ win, "Shift" }, "Left",   function (c) c:move_to_screen(c.screen.index-1) end),
    awful.key({ win, "Shift" }, "Right",  function (c) c:move_to_screen(c.screen.index+1) end)
    )
  end

  -- not sure why we're doing 10+ here 🤷
  globalkeys = gears.table.join(
  globalkeys,
  awful.key({win}, "#10", function() switch_to_tag("web", printmore) end),
  awful.key({win}, "#11", function() switch_to_tag("mail", printmore) end),
  awful.key({win}, "#12", function() switch_to_tag("term", printmore) end),
  awful.key({win}, "#13", function() switch_to_tag("chat", printmore) end),
  awful.key({win, "Shift"}, "#10", function() move_focused_client_to_tag("web") end),
  awful.key({win, "Shift"}, "#11", function() move_focused_client_to_tag("mail") end),
  awful.key({win, "Shift"}, "#12", function() move_focused_client_to_tag("term") end),
  awful.key({win, "Shift"}, "#13", function() move_focused_client_to_tag("chat") end)
  )

  return clientkeys, globalkeys

end

-- some aliases
terminal = 'wezterm start'
browser = 'firefox'
editor = os.getenv('EDITOR') or 'nvim'
editor_cmd = terminal .. ' -e ' .. editor
greenclip_cmd = 'rofi -dpi '
  .. dpi(80)
  .. ' -modi \'clipboard:greenclip print\' -show clipboard -run-command \'{cmd}\' '
rofi_cmd = 'rofi -dpi ' .. dpi(80) .. ' -show run'
rofi_emoji_cmd = 'rofi -dpi ' .. dpi(80) .. ' -show emoji -modi emoji'
rofi_calc_cmd = 'rofi -dpi ' .. dpi(80) .. ' -show calc -modi calc'
rofi_subsuper = 'rofi -dpi ' .. dpi(80) .. ' -show fb -modes \'fb:rofi-subsuper\''
proxified_chromium_cmd =
  'chromium-browser --password-store=basic --incognito --proxy-server="socks://127.0.0.1:8080" --host-resolver-rules="MAP * ~NOTFOUND, EXCLUDE 127.0.0.1"'

-- dropdown terminal from lain
my_dropdown = lain.util.quake({
  app = terminal,
  argname = '--class %s',
  name = 'myshittydropdown',
  height = 0.5,
  followtag = true,
  visible = false,
})

-- Create a wibox for each screen and add it
local taglist_buttons = gears.table.join(
awful.button({ }, 1, function(t) t:view_only() end),
awful.button({ win }, 1, function(t)
  if client.focus then
    client.focus:move_to_tag(t)
  end
end),
awful.button({ }, 3, awful.tag.viewtoggle),
awful.button({ win }, 3, function(t)
  if client.focus then
    client.focus:toggle_tag(t)
  end
end),
awful.button({ }, 4, function(t) awful.tag.viewprev(t.screen) end),
awful.button({ }, 5, function(t) awful.tag.viewnext(t.screen) end)
)

local tasklist_buttons = gears.table.join(
awful.button({ }, 1, function (c)
  if c == client.focus then
    c.minimized = true
  else
    c:emit_signal(
    "request::activate",
    "tasklist",
    {raise = true}
    )
  end
end),
awful.button({ }, 2, function (c)
  c:kill()
end),
awful.button({ }, 4, function ()
  awful.client.focus.byidx(1)
end),
awful.button({ }, 5, function ()
  awful.client.focus.byidx(-1)
end)
)

separator = my_utils.create_separator()

separator_empty = my_utils.create_separator({
  width = 10,
  color = beautiful.bg_normal,
  shape = nil  -- no shape for empty separator
})

separator_reverse = my_utils.create_separator({
  span_ratio = 0.7,
  set_shape = function(cr, width, height)
    gears.shape.parallelogram(cr, width, height)
    -- gears.shape.powerline(cr, width, height, (height / 2) * (-1))
  end
})

-- separators flanking the battery widget; each fills the triangle gap facing
-- the battery with the warning bg when the battery emits its low signal, so
-- the red block reads as continuous between the two slanted separator lines
-- instead of leaving transparent triangles against the battery's square edges
battery_sep_left = my_utils.create_separator({
  span_ratio = 0.7,
  bg_signal = 'widget::battery::low',
  bg_right = beautiful.warning_bg,
  set_shape = function(cr, width, height)
    gears.shape.parallelogram(cr, width, height)
  end
})
battery_sep_right = my_utils.create_separator({
  span_ratio = 0.7,
  bg_signal = 'widget::battery::low',
  bg_left = beautiful.warning_bg,
  set_shape = function(cr, width, height)
    gears.shape.parallelogram(cr, width, height)
  end
})

separator_faint = my_utils.create_separator({
  color = beautiful.bg_focus .. "70"
})

mpris_separator = dynamic_separator.create({
  signal = "widget::mpris::visible",
  initial_visible = false
})

-- Dynamic widget placement for fake screens
-- Containers that can hold dynamic widgets, keyed by screen object
dynamic_widget_containers = {}

-- Build the dynamic widgets layout (touch, rotate, autolock, spotify)
function build_dynamic_widgets_layout()
  local layout = wibox.layout.fixed.horizontal()
  local sc = screens_table and get_total_screen_count(screens_table) or 1
  layout:add(separator_reverse)
  if sc == 1 and (hostname == 'bebop' or hostname == 'splinter') then
    layout:add(touch_widget)
    if hostname == 'bebop' then
      layout:add(rotate_widget)
    end
  end
  layout:add(autolock_widget)
  -- Notification buffer badge; hides itself while the buffer is empty.
  layout:add(notification_history.widget())
  layout:add(mpris_separator)
  layout:add(mpris)
  return layout
end

-- Update which screen shows dynamic widgets based on which is larger in fake screen pairs
function update_dynamic_widgets()
  if not screens_table then return end

  -- Find which screen should have the widgets (larger one in fake pairs, or primary)
  local target_screen = nil
  local largest_width = 0

  for name, props in pairs(screens_table) do
    local dominated_area = false
    local dominated_by_itself = false

    local dominated_parent_name = nil
    if props['is_fake'] then
      dominated_parent_name = props['parent']['name']
    else
      for n2, p2 in pairs(screens_table) do
        if p2['is_fake'] and p2['parent'] and p2['parent']['object'] == props['object'] then
          dominated_parent_name = n2
          break
        end
      end
    end

    if dominated_parent_name then
      -- we have fake screens
      local dominated_parent_props = screens_table[dominated_parent_name]
      if props['is_fake'] then
        dominated_by_itself = props['object'].geometry.width >= props['parent']['object'].geometry.width
      else
        dominated_by_itself = props['object'].geometry.width > dominated_parent_props['object'].geometry.width
      end
      dominated_area = dominated_by_itself
    else
      -- No fake screens: single screen → primary gets it,
      -- dual physical screens → non-primary gets it
      local sc = get_total_screen_count(screens_table)
      dominated_area = (sc == 1) and props['primary'] or not props['primary']
    end

    if dominated_area and props['object'].geometry.width > largest_width then
      largest_width = props['object'].geometry.width
      target_screen = props['object']
    end
  end

  -- Move dynamic widgets to the target screen's container
  local dynamic_layout = build_dynamic_widgets_layout()
  for scr, container in pairs(dynamic_widget_containers) do
    if scr == target_screen then
      container.widget = dynamic_layout
      container.visible = true
    else
      container.widget = nil
      container.visible = false
    end
  end
end

-- battery widget: required here (not with the top requires) because it reads
-- beautiful.* at load time, which is only populated after beautiful.init() above
local battery_widget = require("my_modules/battery")

-- @Reference
-- When a new sound device is added/removed,
-- create a temporary popup to change default output device
-- function sound_device_change(signal)
  -- refresh_sound_popup()
  -- temp_sound_popup = sound_popup
  -- primary_screen = awful.screen.focused()
  -- if docked then
    -- -- Use secondary screen, on the right side
    -- for s in screen do
        -- if not my_utils.is_screen_primary(s) then
            -- primary_screen = s
        -- end
    -- end
  -- end
  -- temp_sound_popup.screen = primary_screen
  -- awful.placement.top_right(temp_sound_popup, {honor_workarea=true})
  -- temp_sound_popup.visible = true
  -- hide_popup = gears.timer {
    -- timeout   = 10,
    -- single_shot = true,
    -- callback  = function()
      -- temp_sound_popup.visible = false
      -- temp_sound_popup = nil
    -- end
  -- }
  -- hide_popup:start()
-- end
-- dbus.add_match("system","type='signal',interface='org.custom.gurkan'")
-- dbus.connect_signal("org.custom.gurkan", sound_device_change)

-- Create a textclock widget and attach the calendar
mytextclock = wibox.widget{
   widget = wibox.widget.textclock,
   format = " %d %b %H:%M (%a) ",
   refresh = 30
}
calendarwidget = lain.widget.cal({
  followtag = true,
  week_number = "left",
  attach_to = { mytextclock },
  notification_preset = {
    font = beautiful.font_big,
    fg = beautiful.fg_normal,
    bg = beautiful.bg_focus
  }
})

-- change tag names dynamically
refresh_tag_name = function()
  for s in screen do
    -- get a list of all tags
    local atags = s.tags
    for _, t in ipairs(atags) do
      local clients_on_this_tag = 0
      for _, c in ipairs(t:clients()) do
        if not c.skip_taskbar then
          clients_on_this_tag = clients_on_this_tag + 1
        end
      end
      local original_name = my_utils.get_first_word(t.name)
      t.name = original_name .. ' ' .. string.rep('ॱ', clients_on_this_tag)
    end
  end
end

-- signal function to execute when a client disappears
client.connect_signal('unmanage', function(c, startup)
  -- dropdown killed: restore pre-dropdown focus instead of picking randomly
  if c.instance == my_dropdown.name then
    if my_dropdown.pre_focus and my_dropdown.pre_focus.valid then
      client.focus = my_dropdown.pre_focus
      my_dropdown.pre_focus:raise()
    end
    my_dropdown.pre_focus = nil
    refresh_tag_name()
    return
  end
  if c.type == 'normal' then
    focus_previous_client(c.screen.selected_tag.name, printmore)
  end
  refresh_tag_name()
end)

psi_timer = gears.timer({
  timeout = 15,
  autostart = true,
  callback = function() psi_widget:check() end,
})

-- spotify is now event-driven via `playerctl --follow` inside my_modules/spotify.lua;
-- no polling timer needed.

nextthing_timer = gears.timer({
  timeout = 30,
  autostart = true,
  call_now = true,
  callback = function() nextthing:check() end,
})

local function screen_organizer(s, screen_count, primary, is_extra)

  debug_print('Now organizing screen: ' .. s['name'], printmore)

  -- Create an imagebox widget which will contain an icon indicating which layout we're using.
  -- We need one layoutbox per screen.
  s['object'].mylayoutbox = awful.widget.layoutbox(s['object'])
  s['object'].mylayoutbox:buttons(
    gears.table.join(
      awful.button({}, 1, function() awful.layout.inc(1) end),
      awful.button({}, 3, function() awful.layout.inc(-1) end),
      awful.button({}, 4, function() awful.layout.inc(1) end),
      awful.button({}, 5, function() awful.layout.inc(-1) end)
    )
  )

  -- some convenience stuff
  if screen_count > 1 then
    taglist_width = dpi(250)
    wibar_height = dpi(25)
  else
    taglist_width = dpi(350)
    wibar_height = dpi(23)
  end

  if not is_extra then
    -- Create a taglist widget
    s['object'].mytaglist = awful.widget.taglist({
      screen = s['object'],
      filter = awful.widget.taglist.filter.all,
      style = {
        shape = gears.shape.powerline,
      },
      layout = {
        spacing = -15,
        spacing_widget = {
          color = beautiful.bg_normal,
          shape = gears.shape.powerline,
          widget = wibox.widget.separator,
        },
        layout = wibox.layout.flex.horizontal,
        forced_width = taglist_width,
        -- max_widget_width = taglist_width /50
      },
      widget_template = {
        {
          {
            {
              id = 'text_role',
              widget = wibox.widget.textbox,
            },
            layout = wibox.layout.flex.horizontal,
          },
          left = 24,
          right = 12,
          widget = wibox.container.margin,
        },
        id = 'background_role',
        widget = wibox.container.background,
      },
      buttons = taglist_buttons,
    })

    -- Create a tasklist widget
    s['object'].mytasklist = awful.widget.tasklist({
      screen = s['object'],
      filter = awful.widget.tasklist.filter.currenttags,
      style = {
        shape = gears.shape.powerline,
      },
      layout = {
        spacing = -15,
        spacing_widget = {
          color = beautiful.bg_normal,
          shape = gears.shape.powerline,
          widget = wibox.widget.separator,
        },
        layout = wibox.layout.flex.horizontal,
      },
      widget_template = {
        {
          {
            {
              id = 'text_role',
              widget = wibox.widget.textbox,
            },
            layout = wibox.layout.flex.horizontal,
          },
          left = 18,
          right = 18,
          widget = wibox.container.margin,
        },
        id = 'background_role',
        widget = wibox.container.background,
      },
      buttons = tasklist_buttons,
    })
  end

  -- Create the wibox
  s['object'].mywibox = awful.wibar({
    position = 'top',
    screen = s['object'],
    height = wibar_height,
  })

  systray_right_widgets = {
    layout = wibox.layout.fixed.horizontal,
  }

  table.insert(systray_right_widgets, separator_empty)
  table.insert(systray_right_widgets, capslock)

  -- On single screen, place dynamic widgets early (before battery/psi/systray)
  if not is_extra and screen_count == 1 then
    local dynamic_container = wibox.container.background()
    dynamic_widget_containers[s['object']] = dynamic_container
    table.insert(systray_right_widgets, dynamic_container)
  end

  if primary then
    -- table.insert(systray_right_widgets, keyboard_widget)
    table.insert(systray_right_widgets, battery_sep_left)
    table.insert(systray_right_widgets, battery_widget)
    table.insert(systray_right_widgets, battery_sep_right)
    table.insert(systray_right_widgets, psi_widget)
    table.insert(systray_right_widgets, separator_reverse)
    table.insert(systray_right_widgets, my_systray)
  end

  -- Create container for dynamic widgets (touch, rotate, autolock, spotify)
  -- These move to the larger screen when fake screens are present
  if primary then
    table.insert(systray_right_widgets, separator_reverse)
    table.insert(systray_right_widgets, mytextclock)
  else
    -- Not visible on single screen, by choice
    table.insert(systray_right_widgets, nextthing)
    table.insert(systray_right_widgets, mpris_lyrics)
    table.insert(systray_right_widgets, separator_empty)
  end
  -- Multi-screen: dynamic container goes after other widgets (as before)
  if not is_extra and screen_count > 1 then
    local dynamic_container = wibox.container.background()
    dynamic_widget_containers[s['object']] = dynamic_container
    table.insert(systray_right_widgets, dynamic_container)
  end
  table.insert(systray_right_widgets, s['object'].mylayoutbox)

  -- Add widgets to the wibox
  if is_extra then
    -- Doesn't get much stuff on this screen by default
    -- Only if we move some shit to it
    s['object'].mywibox:setup({
      layout = wibox.layout.align.horizontal,
      { -- Left widgets
        layout = wibox.layout.align.horizontal,
        separator,
      },
      systray_right_widgets,
    })
  else
    -- Normal setup, tag and taskslists
    s['object'].mywibox:setup({
      layout = wibox.layout.align.horizontal,
      { -- Left widgets
        layout = wibox.layout.align.horizontal,
        s['object'].mytaglist,
        separator,
      },
      { -- Middle widget
        layout = wibox.layout.fixed.horizontal,
        s['object'].mytasklist,
        separator_faint,
      },
      systray_right_widgets,
    })
  end
end

function place_tags(properties, primary, screens_table)
  if my_utils.table_length(screens_table) == 1 then
    -- Only 1 screen here, no need for drama
    for _, tag in pairs(root.tags()) do
      table.insert(screens_table[properties['name']]['tags'], tag)
      if tag.screen ~= properties['object'] then
        tag.screen = properties['object']
      end
    end
  else
    for _, tag in pairs(root.tags()) do
      local first_word = my_utils.get_first_word(tag.name)
      if primary == false and (first_word == 'web' or first_word == 'mail') then
        if tag.screen ~= properties['object'] then
          debug_print('Re-assigning ' .. first_word, printmore)
          tag.screen = properties['object']
          table.insert(screens_table[properties['name']]['tags'], tag)
        else
          debug_print(first_word .. ' is already on correct screen', printmore)
          table.insert(screens_table[properties['name']]['tags'], tag)
        end
      elseif primary == true and (first_word == 'term' or first_word == 'chat') then
        if tag.screen ~= properties['object'] then
          debug_print('Re-assigning ' .. first_word, printmore)
          tag.screen = properties['object']
          table.insert(screens_table[properties['name']]['tags'], tag)
        else
          debug_print(first_word .. ' is already on correct screen', printmore)
          table.insert(screens_table[properties['name']]['tags'], tag)
        end
      end
    end
  end

  -- ordering shit
  for _, tag in pairs(root.tags()) do
    if tag.name == 'term' then
      tag.index = 3
    elseif tag.name == 'mail' then
      tag.index = 2
    elseif tag.name == 'web' then
      tag.index = 1
    else -- chat
      tag.index = 4
    end
  end
end

screens_table = get_screens()

-- Fucking hacks we have to do
if get_total_screen_count(screens_table) > 1 then
  systray_top_margin = dpi(3)
else
  systray_top_margin = 0
end
my_systray = wibox.container.margin(wibox.widget.systray(), 0 , 0, systray_top_margin, 0)

function process_screens(systray, screens_table, printmore)

  systray = systray or nil

  debug_print('Processing screens result: ' .. my_utils.dump(screens_table), printmore)

  local second_screen_already_processed = false
  for name, properties in pairs(screens_table) do
    -- In case we have more than 2 screens, we will register first
    -- non-primary screen as 2nd, others won't get tags.
    if properties['primary'] then
      -- this is the "primary" screen so it should have the systray
      systray.widget:set_screen(properties['object'])
      screen_organizer(properties, get_total_screen_count(screens_table), true, false, false)
      debug_print('Checking tags for: ' .. name .. ' (primary) ', printmore)
      place_tags(properties, true, screens_table)
    else
      screen_organizer(properties, get_total_screen_count(screens_table), false, second_screen_already_processed)
      if second_screen_already_processed then
        debug_print('Extra screen found: ' .. my_utils.dump(properties['object']), printmore)
      else
        debug_print('Checking tags for: ' .. name .. ' (not primary) ', printmore)
        place_tags(properties, false, screens_table)
        second_screen_already_processed = true
      end
    end
  end
  -- define rules since we have filled the screen table
  dofile(config_path .. "my_modules/rc_rules.lua")

  clientkeys, globalkeys = set_keys_after_screen_new(clientkeys, globalkeys, screens_table, printmore)
  dofile(config_path .. "my_modules/rc_clientbuttons.lua")
  root.keys(globalkeys)
  set_rules(clientkeys)

  -- Set initial spotify placement based on screen sizes
  update_dynamic_widgets()
end

-- {{{ Mouse bindings
root.buttons(gears.table.join(
  awful.button({ }, 4, awful.tag.viewprev),
  awful.button({ }, 5, awful.tag.viewnext)
))
-- }}}

-- {{{ Key bindings
globalkeys = gears.table.join(
  -- Standard X11 keys, comes from Fn keys etc.
  awful.key({              }, "XF86MonBrightnessUp",   nil, function() fn_process_action('brightness', 'up') end),
  awful.key({              }, "XF86MonBrightnessDown", nil, function() fn_process_action('brightness', 'down') end),
  awful.key({              }, "XF86AudioRaiseVolume",  nil, function() fn_process_action('sink', 'up') end),
  awful.key({              }, "XF86AudioLowerVolume",  nil, function() fn_process_action('sink', 'down') end),
  awful.key({              }, "XF86AudioMute",         nil, function() fn_process_action('sink', 'toggle') end),
  awful.key({              }, "XF86AudioMicMute" ,     nil, function() fn_process_action('source', 'toggle') end),
  awful.key({              }, "XF86AudioPlay",         nil, function() fn_process_action('media', 'pausetoggle') end),
  awful.key({              }, "XF86AudioStop",         nil, function() fn_process_action('media', 'stop') end),
  awful.key({              }, "XF86AudioPrev",         nil, function()
                                                              fn_process_action('media', 'previous')
                                                              mpris:check()
                                                            end),
  awful.key({              }, "XF86AudioNext",         nil, function()
                                                              fn_process_action('media', 'next')
                                                              mpris:check()
                                                            end),
  -- Ctrl + sound knob switches between tmux panes and firefox tabs 🤯
  -- awful.key({ ctrl         }, "XF86AudioRaiseVolume",  nil, function()
  --                                                             root.fake_input('key_press', 'Ctrl_L')
  --                                                             root.fake_input('key_press', 'Tab')
  --                                                             root.fake_input('key_release', 'Tab')
  --                                                             root.fake_input('key_release', 'Ctrl_L')
  --                                                           end),
  -- awful.key({ ctrl         }, "XF86AudioLowerVolume",  nil, function()
  --                                                             root.fake_input('key_press', 'Shift_L')
  --                                                             root.fake_input('key_press', 'Ctrl_L')
  --                                                             root.fake_input('key_press', 'Tab')
  --                                                             root.fake_input('key_release', 'Tab')
  --                                                             root.fake_input('key_release', 'Ctrl_L')
  --                                                             root.fake_input('key_release', 'Shift_L')
  --                                                           end),
  -- Win + sound knob switches between all windows 🤯
  awful.key({ win          }, "XF86AudioRaiseVolume",  nil, function()
                                                              root.fake_input('key_press', 196)
                                                              root.fake_input('key_release', 196)
                                                            end),
  awful.key({ win          }, "XF86AudioLowerVolume",  nil, function()
                                                              root.fake_input('key_press', 'Shift_L')
                                                              root.fake_input('key_press', 196)
                                                              root.fake_input('key_release', 196)
                                                              root.fake_input('key_release', 'Shift_L')
                                                            end),
  -- Smart plug toggle
  -- awful.key({              }, "XF86HomePage",          nil, function() awful.spawn(bulb_toggle) end),
  -- For laptop, which doesn't have next/prev buttons
  awful.key({ ctrl         }, "XF86AudioRaiseVolume",  nil, function()
                                                              fn_process_action('media', 'next')
                                                              mpris:check()
                                                            end),
  awful.key({ ctrl         }, "XF86AudioLowerVolume",  nil, function()
                                                              fn_process_action('media', 'previous')
                                                              mpris:check()
                                                            end),
  awful.key({ win          }, "F9",                    nil, function() capslock.spawn_and_check("rofi-pulse-select sink") end),
  -- Dropdown terminal: F12
  awful.key({              }, "F12",                   nil, function()
    -- record focused client before showing, so we can restore on unmanage
    if not my_dropdown.visible then
      my_dropdown.pre_focus = client.focus
    end
    my_dropdown:toggle()
  end),
  awful.key({              }, "Print",                 nil, function() awful.spawn("flameshot gui") end),
  awful.key({ "Shift"      }, "Print",                      function() awful.spawn("flameshot full -c") end),
  -- rofi grabs the keyboard, so awesome misses a Caps_Lock press inside it;
  -- spawn_and_check resyncs the capslock widget when the popup exits
  awful.key({ ctrl         }, "space",                      function() capslock.spawn_and_check(rofi_cmd) end),
  awful.key({              }, "F9",                    nil, function() capslock.spawn_and_check(rofi_emoji_cmd) end),
  awful.key({ ctrl         }, "F9",                    nil, function() capslock.spawn_and_check(rofi_calc_cmd) end),
  awful.key({ "Shift"      }, "F9",                    nil, function() capslock.spawn_and_check(rofi_subsuper) end),
  awful.key({ ctrl, alt    }, "c",                          function() capslock.spawn_and_check(greenclip_cmd) end),
  awful.key({ win          }, "p",                          function() capslock.spawn_and_check("rofi-rbw") end),
  awful.key({ ctrl, alt    }, "t",                          function() awful.spawn(terminal) end),
  awful.key({ win          }, "t",                          function() awful.spawn('trayplay') end),
  awful.key({ win          }, "XF86WakeUp",            nil, function() awful.spawn("sudo systemctl suspend") end),
  awful.key({ alt, "Shift" }, "t",                          function() awful.spawn("wezterm --config-file /home/gurkan/.config/wezterm/old-nomux.lua start") end),
  awful.key({ win          }, "c",                          function() awful.spawn("chromium-browser --password-store=basic") end),
  awful.key({ ctrl, alt    }, "p",                          function() notifytest() end),
  awful.key({ win          }, "f",                          function() awful.spawn(browser) end),
  awful.key({ win          }, "l",                          function() awful.spawn("sudo slock") end),
  -- awful.key({ win, "Shift" }, "l",                          function() awful.spawn("xdotool search --name \" Slack\" windowactivate &&  sleep 1 && xdotool key ctrl+k && sleep 0.8 && xdotool key g u r k a n Return && sleep 0.8 && xdotool key slash a w a y Return && sleep 0.8 && xdotool key slash s t a t u s space semicolon a y o o semicolon space l u n c h Return") end),
  -- If something goes wrong with loose setup
  awful.key({ win          }, "r",                          function() awful.spawn("loose rotate --interactive") end),
  -- Cycle between available layouts
  awful.key({ win          }, "space",                      function() awful.layout.inc(1) end),
  awful.key({ win          }, "x",                          function() awful.spawn("pcmanfm-qt") end),
  -- Floating-window movement guide: hints for Move/Expand/Shrink per edge
  awful.key({}, "F10", nil, function() movement_guide.toggle() end),
  awful.key({ win,         }, "Tab",                        function() awful.tag.viewnext(get_screen_of_focused()) end),
  -- There is no "win-capslock", we meant win-tab probably
  awful.key({ win,         }, "Caps_Lock",                  function() awful.tag.viewnext(get_screen_of_focused()) end),
  awful.key({ win, "Shift" }, "Tab",                        function() awful.tag.viewprev(get_screen_of_focused()) end),
  awful.key({ win, "Shift" }, "c",                          function() awful.spawn(proxified_chromium_cmd) end),
  -- awful.key({ win, ctrl    }, "q",                          awesome.quit),
  -- Saving is handled by the 'exit' signal handler, which this goes through
  awful.key({ win, ctrl    }, "r",                          awesome.restart),
  awful.key({ win, "Shift" }, "z",                          unminimize_client),
  -- Re-read notifications that already timed out
  awful.key({ win          }, "n",                          function() notification_history.toggle() end),
  -- Step the fake screen boundary through the split presets. Global rather than
  -- a clientkey like F7/F8 so it also works on an empty tag.
  awful.key({ win          }, "F6",                    nil, function()
                                                              cycle_screen_split(awful.screen.focused(), screens_table)
                                                              update_dynamic_widgets()
                                                            end)
)
local function toggle_vpn(connection)
  local name = connection
  if type(connection) == "table" then
    name = connection[nixos_profile.refresh()]
  end
  if name then awful.spawn({ "petctl", "net", "vpn", "toggle", name }) end
end
if ( hostname == "splinter" ) then
  gears.table.merge(globalkeys, gears.table.join(
    awful.key({ win          }, "v",                          function() toggle_vpn("Innogames Wireguard (Primary)") end),
    awful.key({ win, "Shift" }, "v",                          function() toggle_vpn("Innogames Wireguard (Secondary)") end)
  ))
  -- Shortcut cemetery
  -- awful.key({ win          }, "u",                          function() awful.spawn("/home/gurkan/clicky") end),
  -- awful.key({ ctrl, alt    }, "p",                          function() reset_pulse() end),
  -- awful.key({ win          }, "k",                          function() keyboard_widget:toggle() end),
  -- awful.key({ win          }, "e",                          function() keyboard_widget:toggle() end),
elseif ( hostname == "bebop" ) then
  gears.table.merge(globalkeys, gears.table.join(
    awful.key({ win          }, "v",                          function() toggle_vpn({
                                                                work = "Innogames Wireguard (Primary)",
                                                                private = "Truenas connection for bebop",
                                                              }) end),
    awful.key({ win, "Shift" }, "v",                          function() toggle_vpn({
                                                                work = "Innogames Wireguard (Secondary)",
                                                              }) end)
  ))
end

-- needed for capslock helper
gears.table.merge(globalkeys, capslock.possible_combinations)

-- Signal function to execute when a new client appears.
client.connect_signal("manage", function (c)
  refresh_tag_name()
  -- Set the windows at the slave,
  -- i.e. put it at the end of others instead of setting it master.
  if not awesome.startup then awful.client.setslave(c) end

  if awesome.startup
    and not c.size_hints.user_position
    and not c.size_hints.program_position then
    -- Prevent clients from being unreachable after screen count changes.
    awful.placement.no_offscreen(c)
  end
end)

-- Telegram Media viewer keeps requesting fullscreen — block it
client.connect_signal("property::fullscreen", function(c)
  if c.class == "TelegramDesktop" and c.name == "Media viewer" and c.fullscreen then
    c.fullscreen = false
    return
  end
  -- Alternative fullscreen keeps c.fullscreen false and owns the shape itself;
  -- re-chamfering here would cut the corner of a window spanning the panel.
  if real_fullscreen_active(c) then return end
  -- Remove cut corners in fullscreen, restore when leaving
  if c.fullscreen then
    c.shape = gears.shape.rectangle
  else
    c.shape = helpers.chamfer()
  end
end)

client.connect_signal('property::minimized', function(c)
  -- If a sticky window is minimized, ensure it's visible on taskbar
  if c.sticky then
    c.skip_taskbar = false
  end
  if c.type == 'normal' then
    focus_previous_client(c.screen.selected_tag.name, printmore)
  end
end)

client.connect_signal('focus', function(c)
  -- If a sticky window is unminimized, remove from taskbar
  if c.sticky and not c.minimized then
    c.skip_taskbar = true
  end
  -- border setup
  c.border_color = beautiful.border_focus
  -- transparency
  -- if c.opacity == 0.95 then
    -- c.opacity = 1
  -- end
end)

-- Screen handling
local screen_change_in_progress = false
local screen_change_timer = nil

screen.connect_signal('list', function()
  debug_print('List signal received', printmore)

  if screen_change_in_progress then
    debug_print('Screen change already in progress, skipping this signal', printmore)
    return
  end

  screen_change_in_progress = true
  debug_print('Starting screen change timer (2 secs)', printmore)

  -- Cancel any existing timer
  if screen_change_timer then
    screen_change_timer:stop()
  end

  screen_change_timer = gears.timer.start_new(2, function()
    screens_table = get_screens()

    -- Reconfigure systray size when screens change
    debug_print('Total screen count after screen change: ' .. get_total_screen_count(screens_table), printmore)
    if get_total_screen_count(screens_table) > 1 then
      my_systray.widget:set_base_size(dpi(20))
    else
      my_systray.widget:set_base_size(dpi(24))
    end

    process_screens(my_systray, screens_table, printmore)

    -- Fresh wibars come up with the theme background, so re-tint them.
    nixos_profile.refresh({ force = true })

    screen_change_in_progress = false
    screen_change_timer = nil
    return false  -- don't repeat
  end)
end)

-- Configure systray size based on total screen count (including fake screens)
debug_print('Total screen count: ' .. get_total_screen_count(screens_table), printmore)
if get_total_screen_count(screens_table) > 1 then
  my_systray.widget:set_base_size(dpi(20))
else
  my_systray.widget:set_base_size(dpi(24))
end

process_screens(my_systray, screens_table, printmore)

-- Must run after the wibars exist; the tint is applied to live widgets, not
-- only to the beautiful table.
nixos_profile.refresh({ force = true })

tag.connect_signal('request::screen', function(t)
  -- recover tags on a removed screen
  osd.toast('Recovering tag ' .. t.name, { icon = 'tag' })
  for s in screen do
    t.screen = s
    my_dropdown.screen = s
    my_dropdown.visible = false
    return
  end
end)

-- I only need 2 of these though 😬 max, tile or bust.
tag.connect_signal('request::default_layouts', function()
  -- awful.layout.append_default_layouts({
  --   awful.layout.suit.tile,
  --   awful.layout.suit.max,
  -- }) # Changed on awesome-git
  awful.layout.layouts = {
    awful.layout.suit.tile,
    awful.layout.suit.max,
  }
end)

client.connect_signal('mouse::enter', function(c)
  if c.ontop and c.sticky and c.skip_taskbar and c.marked then
    c.opacity = 0.9
    -- Run away from mouse, to the other side of the screen
    if c.x > (c.screen.geometry.x + c.screen.geometry.width - 600) then
      c:relative_move(-(c.screen.geometry.width - c.width), 0, 0, 0)
    else
      c:relative_move((c.screen.geometry.width - c.width), 0, 0, 0)
    end
  end
end)

-- @Reference: Reflect click to the client below
-- Still can't "undo" click on the original client, but fun to play
-- client.connect_signal("button::press", function (c)
-- if c.ontop and c.sticky and c.skip_taskbar and c.marked then
-- next_client = awful.client.next (1, c, true)
-- helpers.async("xdotool click --window " .. next_client.window .. " 1", function(out)
-- end)
-- end
-- end)

-- Add a titlebar if titlebars_enabled is set to true in the rules.
client.connect_signal('request::titlebars', function(c)
  -- buttons for the titlebar
  local buttons = gears.table.join(
    awful.button({}, 1, function()
      c:emit_signal('request::activate', 'titlebar', { raise = true })
      awful.mouse.client.move(c)
    end),
    awful.button({}, 3, function()
      c:emit_signal('request::activate', 'titlebar', { raise = true })
      awful.mouse.client.resize(c)
    end)
  )

  awful.titlebar(c):setup({
    { -- Left
      awful.titlebar.widget.iconwidget(c),
      buttons = buttons,
      layout = wibox.layout.fixed.horizontal,
    },
    { -- Middle
      { -- Title
        align = 'center',
        widget = awful.titlebar.widget.titlewidget(c),
      },
      buttons = buttons,
      layout = wibox.layout.flex.horizontal,
    },
    { -- Right
      awful.titlebar.widget.floatingbutton(c),
      awful.titlebar.widget.maximizedbutton(c),
      awful.titlebar.widget.stickybutton(c),
      awful.titlebar.widget.ontopbutton(c),
      awful.titlebar.widget.closebutton(c),
      layout = wibox.layout.fixed.horizontal(),
    },
    layout = wibox.layout.align.horizontal,
  })
end)

awesome.connect_signal('save-tags', function()
  -- We are about to exit / restart awesome, save our last used tag.
  -- Emitted by loose's pre hook, before it changes the screen layout, so the
  -- state lands under the screen keys that are still current at that moment.
  save_current_tags(screens_table)
end)

awesome.connect_signal('exit', function(restarting)
  -- Covers the restart paths loose does not drive (Win+Ctrl+R, a hand-typed
  -- awesome.restart(), awesome.quit). A crash still emits nothing.
  save_current_tags(screens_table)
end)

tag.connect_signal('property::layout', function(t)
  -- make the focused window master on layout change
  local c = client.focus
  if c and awful.layout.get(t.screen).name == 'max' then
    awful.client.setmaster(c)
    c:raise()
  end
end)

client.connect_signal('property::size', function(c)
  -- workaround for exiting fullscreen on floating windows
  -- some params do not stay as they should, so we enforce them
  if c.floating and c.skip_taskbar and not c.fullscreen then
    c.sticky = true
    c.ontop = true
  end
end)

client.connect_signal('unfocus', function(c)
  -- border setup
  c.border_color = beautiful.border_normal

  -- transparency
  -- if c.opacity == 1 and not c.fullscreen then
    -- c.opacity = 0.95
  -- end

  -- auto-hide dropdown
  if c.instance == my_dropdown.name then
    my_dropdown.visible = false
    my_dropdown:display()
  end
end)

-- Notification popups anchor to a screen corner, and on a split ultrawide the
-- focused half's right edge is the seam in the middle of the panel, so they
-- pile up there instead of on the edge of the monitor. Hand every popup to the
-- half that owns the physical right edge, matching where the OSD shows up.
--
-- The screen is picked in request::screen ('new'), which register() emits
-- before it inserts the notification into naughty.notifications[s][position]
-- and stamps `idx`. Changing the screen after that point moves the entry via
-- update_index, which leaves `idx` stale, and cleanup() then fails its
-- `notifications[scr][position][idx] == self` assert when a later popup is
-- closed before an earlier one on the same screen.
-- Works whether it runs before or after naughty.default_screen_handler: a nil
-- n.screen makes panel_right_screen fall back to the focused screen.
naughty.connect_signal('request::screen', function(n, context)
  if context ~= 'new' then
    return
  end
  local ok, s = pcall(panel_right_screen, n.screen)
  if ok and s and s ~= n.screen then
    pcall(function() n.screen = s end)
  end
end)

-- HACK START --
-- Git version workaround, shit is not complete (e.g. slack does not switch to)
-- alerting chat etc. but at least hovers the app itself
-- https://github.com/awesomeWM/awesome/issues/3182 waiting for proper fix
naughty.connect_signal('destroyed', function(n, reason)
  local client_to_jump = nil
  -- An action button already told the app what to do, raising it on top of
  -- that would undo the point of answering from the popup.
  if n.closing_by_action then
    return
  end
  if reason == require('naughty.constants').notification_closed_reason.dismissed_by_user then
    -- naughty answers with an empty table when it knows no sender client
    if n.clients and #n.clients > 0 then
      -- notification thingy (maybe) gave us some client names, use them
      for _, notification_client in ipairs(n.clients) do
        if not notification_client then
          -- Means this is nothingburger
          goto noclient
        end
        client_to_jump = notification_client
        debug_print('Jumping to notification-client: ' .. tostring(client_to_jump.name), printmore)
        break
        ::noclient::
      end
    else
      -- no notification client is here
      -- we will just assume when we clicked the pop-up, we have created
      -- an urgent client. So we will be optimistic, will just jump to it
      client_to_jump = get_latest_urgent_client()
      if client_to_jump then
        debug_print('Jumping to latest urgent one: ' .. tostring(client_to_jump.name), printmore)
      end
    end
  end
  if client_to_jump then
    local x, y, prev_scr = save_mouse_location()
    client_to_jump:jump_to()
    restore_mouse_location(x, y, prev_scr, printmore, true)
  end
end)

client.connect_signal('property::urgent', function(c)
    if c.urgent then
        c.urgent_since = os.time()
    end
end)
-- HACK END --

-- A terminal asks for activation over EWMH only from its own config, e.g.
-- wezterm's window:focus() after a click on an llm-custody request
-- notification. The stock handler just marks a client on a hidden tag as
-- urgent, so the tag is viewed here for the terminal classes.
local ewmh_jump_classes = {
  ['mainqterm'] = true,
  ['org.wezfurlong.wezterm'] = true,
}
client.connect_signal('request::activate', function(c, context)
  if context ~= 'ewmh' or not ewmh_jump_classes[c.class] or c:isvisible() then
    return
  end
  local x, y, prev_scr = save_mouse_location()
  c:jump_to()
  -- Keyboard focus stays on the terminal, only the pointer goes back.
  restore_mouse_location(x, y, prev_scr, printmore, false)
end)

-- Show OSD notification of current status on volume:change signal
awesome.connect_signal('volume::change', function()
  -- Mute flag and level in one call: the mute card shows the level too, and two
  -- reads can straddle an output switch and mix the two sinks' answers.
  awful.spawn.easy_async('pamixer --get-mute --get-volume', function(stdout, stderr, reason, exit_code)
    local muted = stdout:match('true') ~= nil
    local volume = tonumber(stdout:match('%d+'))
    if muted then
      osd.mute(volume)
    else
      osd.volume(volume)
    end
  end)
end)

-- Show OSD notification of current brightness on brightness:change signal
awesome.connect_signal('brightness:change', function()
  show_panel_brightness()
end)

-- When switching to a tag with urgent clients, raise them.
awful.tag.attached_connect_signal(s, 'property::selected', function()
  local urgent_clients = function(c) return c.urgent end
  for c in awful.client.iterate(urgent_clients) do
    if c.first_tag == mouse.screen.selected_tag then
      client.focus = c
      c:raise()
    end
  end
end)

awesome.connect_signal('startup', function(s, state)
  run_once('sleep 3 && firefox', 'firefox')
  -- only makes sense on this laptop
  if ( hostname == 'splinter' ) then
    run_once('sleep 5 && slack -s', 'slack')
  end
  -- on-screen keyboard
  if ( hostname == 'bebop' ) then
    run_once('onboard')
  end
  run_once('sleep 8 && thunderbird', 'rbird')
  run_once('sleep 3 && XDG_CURRENT_DESKTOP=gnome Telegram', 'Telegram')
  run_once('pasystray')
  run_once("wezterm-mux-server --daemonize", "wezterm-mux-server")
  run_once("wezterm connect default --class mainqterm", "mainqterm")
  run_once('picom')

  -- standard alt+tab
  run_once(
    'alttab -w 1 -t 400x300 -frame "'
      .. string.upper(beautiful.fg_normal)
      .. '" -i 100x100 -font xft:firacode-20',
      '400x300'
  )
  -- Alt+Tab for switching all windows
  run_once(
    'alttab -w 1 -t 250x100 -frame "'
      .. string.upper(beautiful.fg_normal)
      .. '" -d 1 -kk 0x1008ff49 -mk Super_L -i 50x50 -font xft:firacode-10 -vertical -p none',
    '0x1008ff49'
  )
end)

debug_print("Last state of the screens table is: \n" .. my_utils.dump(screens_table), printmore)
-- Before the tag view is restored: moving the fake screen boundary reflows
-- clients, and doing that after the tags are selected makes the restore visibly
-- jump around.
load_screen_splits(screens_table, printmore)
load_last_active_tags(screens_table, printmore)
-- vim: set ts=2 sw=2 tw=0 :
