-- Single source of truth for names, counts and constants.
-- Included at plugin top level so design-time and runtime code cannot drift apart.

-- Prefix of every Debug Output line, as "[<log_tag>][<kind>] message".
log_tag = "gude";

-- Property names.
prop_debug = "Debug Print";
prop_port_count = "Port Count";
prop_protocol = "Protocol";
prop_status_page = "Status Page";
prop_poll_interval = "Poll Interval (s)";
prop_step_delay = "Sequence Step Delay (ms)";
prop_all_off_order = "All Off Order";

-- Property limits and defaults.
min_port_count = 1;
max_port_count = 16;
default_port_count = 8;           -- Expert Power Control 8031
default_protocol = "http";        -- "https" if HTTP is disabled on the device
default_status_page = "statusjsn.js"; -- if feedback stays empty, try "status.json"
default_poll_interval = 5;        -- seconds, 0 = no polling
default_step_delay_ms = 500;      -- staggers inrush current during All On / All Off
default_all_off_order = "Reverse"; -- All Off switches N..1, the reverse of the power-up order
http_timeout = 5;                 -- seconds

-- Control names. port_name and port_power are groups with one element per port.
ctrl_ip_address = "ip_address";
ctrl_username = "username";
ctrl_password = "password";
ctrl_status = "status";
ctrl_online = "online";
ctrl_all_on = "all_on";
ctrl_all_off = "all_off";
ctrl_port_name = "port_name";
ctrl_port_power = "port_power";

main_page_name = "Main";

-- Page order in Q-SYS Designer.
PageNames = { main_page_name };

function indexed_name(base, index)
  return base .. " " .. index;
end

-- Name of element `index` of a control declared with `count`. A control with Count = 1 is one
-- object named "<base>", not a group.
function member_name(base, count, index)
  if count == 1 then
    return base;
  end
  return indexed_name(base, index);
end

-- Forces a Port Count property value into min_port_count .. max_port_count.
function normalize_port_count(value)
  local number = tonumber(value) or default_port_count;
  return clamp(math.floor(number), min_port_count, max_port_count);
end

-- Port Count from the design-time property table of a Get* function.
function port_count_from(props)
  local entry = props and props[prop_port_count];
  return normalize_port_count(entry and entry.Value);
end
