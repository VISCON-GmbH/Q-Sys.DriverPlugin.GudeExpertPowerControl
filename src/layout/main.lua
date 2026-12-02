if current_page == main_page_name then
  local port_count = port_count_from(props);
  local cols = layout_kit.build_columns({
    { key = "label", label = "Connection", width = 70 },
    { key = "field", width = 180 },
    { key = "gap", width = 16 },
    { key = "port", label = "Port", width = 36 },
    { key = "name", label = "Name", width = 160 },
    { key = "power", label = "Power", width = 70 },
  });
  layout_kit.page_title(graphics, PluginName .. " v" .. PluginInfo.Version,
    cols.right_edge - layout_kit.margin);
  layout_kit.add_header(graphics, cols);

  -- Left block: connection settings, All On / All Off and device feedback.
  local connection_rows = {
    { text = "IP Address", name = ctrl_ip_address },
    { text = "Username", name = ctrl_username },
    { text = "Password", name = ctrl_password },
  };
  for row, entry in ipairs(connection_rows) do
    layout_kit.label(graphics, entry.text, cols.label.x, layout_kit.row_y(row), cols.label.width);
    layout_kit.place(layout, entry.name, cols.field, row, { Style = "Text" });
  end

  local half_width = math.floor((cols.field.width - layout_kit.col_gap) / 2);
  layout_kit.place_at(layout, ctrl_all_on, cols.field.x, layout_kit.row_y(4), half_width,
    layout_kit.row_height, {
      Style = "Button",
      ButtonStyle = "Trigger",
      Legend = "All On",
      Color = layout_kit.success_color,
    });
  layout_kit.place_at(layout, ctrl_all_off, cols.field.x + half_width + layout_kit.col_gap,
    layout_kit.row_y(4), half_width, layout_kit.row_height, {
      Style = "Button",
      ButtonStyle = "Trigger",
      Legend = "All Off",
      Color = layout_kit.failure_color,
    });

  layout_kit.label(graphics, "Status", cols.label.x, layout_kit.row_y(5), cols.label.width);
  layout_kit.place(layout, ctrl_status, cols.field, 5,
    { Style = "Text", Color = layout_kit.readout_color });
  layout_kit.label(graphics, "Online", cols.label.x, layout_kit.row_y(6), cols.label.width);
  layout_kit.place_at(layout, ctrl_online, cols.field.x, layout_kit.row_y(6),
    layout_kit.row_height, layout_kit.row_height, { Style = "Led", Color = layout_kit.success_color });

  -- Right block: one row per port.
  for port = 1, port_count do
    layout_kit.label(graphics, tostring(port), cols.port.x, layout_kit.row_y(port), cols.port.width,
      { HTextAlign = "Center" });
    layout_kit.place(layout, member_name(ctrl_port_name, port_count, port), cols.name, port,
      { Style = "Text", Color = layout_kit.readout_color });
    layout_kit.place(layout, member_name(ctrl_port_power, port_count, port), cols.power, port, {
      Style = "Button",
      ButtonStyle = "Toggle",
      Legend = "On",
      Color = layout_kit.success_color,
    });
  end
end
