-- Notification popups drawn to match the OSD (my_modules/osd.lua).
--
-- naughty stays in charge of everything that makes a notification more than an
-- OSD card: the dbus service, stacking, timeouts, actions, click-to-dismiss.
-- Only the rendering is taken over, so a notification and an OSD card on screen
-- at the same moment share one surface (translucent bg, hairline border, small
-- corner radius) and one color language: the accent on the border and title
-- says what kind of event it is before the text is read.
--
-- Must be required after beautiful.init(), the theme is read at display time
-- but the naughty widgets below resolve their defaults when first loaded.

local beautiful = require('beautiful')
local naughty = require('naughty')
local wibox = require('wibox')
local dpi = beautiful.xresources.apply_dpi
local my_utils = require('my_modules/my_utils')

-- naughty owns notification placement, but its layout does not know about the
-- separate OSD popup. Track the visible boxes so the OSD can reserve the
-- space below the top-right stack. Weak keys keep destroyed boxes collectable
-- even if signal cleanup is delayed.
local active_boxes = setmetatable({}, { __mode = 'k' })

local function update_notification_bottom(screen)
  local bottom = nil

  for box, box_screen in pairs(active_boxes) do
    if box_screen == screen and box:get_position() == 'top_right' then
      local geo = box:geometry()
      if geo.height > 0 then
        local edge = geo.y + geo.height
        if not bottom or edge > bottom then
          bottom = edge
        end
      end
    end
  end

  if osd and osd.set_notification_bottom then
    osd.set_notification_bottom(screen, bottom)
  end
end

-- Urgency is the only thing that picks the accent. Colors a sender or a rule
-- puts on the notification itself (bg, border_color) are deliberately not
-- honored: one app with its own palette is enough to break the family look.
local function accent_for(n)
  return beautiful['notification_accent_' .. tostring(n.urgency)]
    or beautiful.notification_accent_normal
    or beautiful.fg_normal
end

-- naughty.widget.title colors itself from the notification's fg, which is also
-- what the message uses, so the two could never differ. This one takes the
-- accent instead, mirroring the OSD card: first line in the accent, the rest in
-- the regular foreground.
local function title_widget(accent)
  local tb = wibox.widget({
    widget = wibox.widget.textbox,
    font = beautiful.font,
    valign = 'center',
  })

  local function update(n)
    local title = n.title or ''
    -- an empty textbox still claims a line (lain's calendar has no title)
    tb.visible = title ~= ''
    tb:set_markup_silently(
      string.format('<span foreground="%s">%s</span>', accent, my_utils.pango_escape(title))
    )
  end

  -- naughty.layout.box hands the notification to every widget in the template
  -- that has this setter. rawset because the widget's __newindex would treat a
  -- plain assignment as a property write.
  rawset(tb, 'set_notification', function(_, n)
    update(n)
    -- apps update a live notification in place (replaces_id), e.g. progress
    n:connect_signal('property::title', update)
  end)

  return tb
end

-- Senders that honor the advertised "body-markup" capability (Telegram, most
-- Qt and GTK apps) deliver the body as markup with every entity escaped, while
-- notify-send style senders deliver raw text. The body is therefore tried as
-- markup first, which renders &quot; &apos; &#39; and friends as the characters
-- they stand for, and is shown as escaped plain text when pango rejects it
-- (a bare '&' or '<' in raw text).
local function message_widget()
  local tb = wibox.widget({
    widget = wibox.widget.textbox,
    wrap = 'word',
    valign = 'center',
  })

  local function update(n)
    local body = n.message or ''
    local fg = n.fg or beautiful.notification_fg or beautiful.fg_normal
    local wrap = '<span foreground="' .. fg .. '">%s</span>'
    tb:set_font(n.font or beautiful.notification_font or beautiful.font)

    -- the spec's <a> and <img> are not pango tags, links keep their text
    local as_markup =
      body:gsub('<br%s*/?>', '\n'):gsub('<a%s[^>]*>', ''):gsub('</a>', ''):gsub('<img%s[^>]*>', '')
    if not tb:set_markup_silently(wrap:format(as_markup)) then
      tb:set_markup_silently(wrap:format(my_utils.pango_escape(body)))
    end
  end

  rawset(tb, 'set_notification', function(_, n)
    update(n)
    n:connect_signal('property::message', update)
  end)

  return tb
end

-- Pressing an action button ("Mark as read", "Reply") is a complete answer to
-- the notification: the sender gets the action and the popup closes. naughty
-- closes it with the same reason as a click on the body, so the notification
-- is flagged for the duration of the call, which is what lets a `destroyed`
-- handler tell the two apart (rc.lua raises the source client only for a body
-- click). The close happens synchronously inside invoke().
local function flag_action_invocations(n)
  for _, action in ipairs(n.actions or {}) do
    local invoke = action.invoke
    action.invoke = function(self, ...)
      n.closing_by_action = true
      invoke(self, ...)
      n.closing_by_action = false
    end
  end
end

naughty.connect_signal('request::display', function(n)
  local accent = accent_for(n)

  flag_action_invocations(n)

  -- bg, shape and border width come from beautiful.notification_*, which the
  -- theme derives from the OSD's values.
  local box = naughty.layout.box({
    notification = n,
    border_color = accent,
    widget_template = {
      {
        {
          {
            naughty.widget.icon,
            {
              title_widget(accent),
              message_widget(),
              spacing = dpi(2),
              layout = wibox.layout.fixed.vertical,
            },
            fill_space = true,
            spacing = dpi(10),
            layout = wibox.layout.fixed.horizontal,
          },
          naughty.list.actions,
          spacing = dpi(8),
          layout = wibox.layout.fixed.vertical,
        },
        margins = beautiful.notification_margin,
        widget = wibox.container.margin,
      },
      strategy = 'max',
      width = beautiful.notification_max_width,
      widget = wibox.container.constraint,
    },
  })

  if not box then
    return
  end

  local screen = box.screen
  active_boxes[box] = screen

  box:connect_signal('property::geometry', function() update_notification_bottom(screen) end)

  n:connect_signal('destroyed', function()
    active_boxes[box] = nil
    update_notification_bottom(screen)
  end)

  update_notification_bottom(screen)
end)
