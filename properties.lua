table.insert(props, {
  Name = prop_port_count,
  Type = "integer",
  Min = min_port_count,
  Max = max_port_count,
  Value = default_port_count
});
table.insert(props, {
  Name = prop_protocol,
  Type = "enum",
  Choices = { "http", "https" },
  Value = default_protocol
});
table.insert(props, {
  Name = prop_status_page,
  Type = "string",
  Value = default_status_page
});
table.insert(props, {
  Name = prop_poll_interval,
  Type = "integer",
  Min = 0,
  Max = 3600,
  Value = default_poll_interval
});
table.insert(props, {
  Name = prop_step_delay,
  Type = "integer",
  Min = 0,
  Max = 10000,
  Value = default_step_delay_ms
});
table.insert(props, {
  Name = prop_all_off_order,
  Type = "enum",
  Choices = { "Reverse", "Forward" },
  Value = default_all_off_order
});
table.insert(props, {
  Name = prop_debug,
  Type = "enum",
  Choices = { "None", "Tx/Rx", "Tx", "Rx", "Function Calls", "All" },
  Value = "None"
});
