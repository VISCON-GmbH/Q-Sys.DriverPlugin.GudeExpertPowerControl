-- HTTP client for the Gude Expert Power Control: request queue, polling and port feedback.
--
-- Request: <protocol>://<ip>/<status page>?components=1[&cmd=1&p=<port>&s=<0|1>]
-- The reply lists the state of every output, so each answer, also that of a switch command,
-- refreshes the feedback of all ports.
--
-- One request runs at a time. Port commands, All On / All Off steps and polls wait in a queue, so
-- a single-port command during an All On sequence runs after the sequence step in progress.

local rapidjson = require("rapidjson");

device = {};

device.port_count = normalize_port_count(config.values[prop_port_count]);
device.protocol = (config.values[prop_protocol] == "https") and "https" or default_protocol;
device.status_page = trim(config.values[prop_status_page]):gsub("^/+", "");
if device.status_page == "" then
  device.status_page = default_status_page;
end
device.poll_time = math.max(0, tonumber(config.values[prop_poll_interval]) or default_poll_interval);
device.step_delay = math.max(0, tonumber(config.values[prop_step_delay]) or default_step_delay_ms) / 1000;
device.off_reverse = config.values[prop_all_off_order] ~= "Forward";

device.queue = {};          -- Jobs waiting to run: { query, delay, on_done }.
device.busy = false;        -- A request is in flight, or a step delay is running.
device.sequence_active = false; -- An All On / All Off sequence is queued or running.
device.known = {};          -- Last state reported by the device, per port (true = on).
device.poll_timer = Timer.New(); -- Stored in the module table so the GC keeps it.

--- Control of one port, for a group declared with Count = device.port_count.
---@param base string Group name, for example ctrl_port_power.
---@param port number 1-based port number.
function device.port_control(base, port)
  if device.port_count == 1 then
    return Controls[base];
  end
  return Controls[base][port];
end

--- Shows `message` in the Status control and the Function Calls log.
function device.report(message)
  log.fn(message);
  Controls[ctrl_status].String = message;
end

function device.set_online(state)
  Controls[ctrl_online].Boolean = state;
end

function device.address()
  return trim(Controls[ctrl_ip_address].String);
end

function device.headers()
  local headers = {};
  local user = Controls[ctrl_username].String;
  if user ~= "" then
    headers["Authorization"] = "Basic " .. Crypto.Base64Encode(user .. ":" .. Controls[ctrl_password].String);
  end
  return headers;
end

--- Copies the output list of a status reply into the port controls.
---@return boolean ok False if the reply is not a status reply.
function device.apply_feedback(data)
  local decoded, obj = pcall(rapidjson.decode, data or "");
  if not decoded or type(obj) ~= "table" or type(obj.outputs) ~= "table" then
    return false;
  end
  for port, output in ipairs(obj.outputs) do
    if port > device.port_count then
      break;
    end
    if type(output) == "table" then
      local on = (output.state == 1);
      device.known[port] = on;
      device.port_control(ctrl_port_power, port).Boolean = on;
      -- A JSON null decodes to a sentinel table, not nil, so test the type.
      device.port_control(ctrl_port_name, port).String = (type(output.name) == "string") and output.name or "";
    end
  end
  return true;
end

--- Sends one request. Calls on_done(ok) once; ok is true for HTTP 200.
---@param query string Extra query string, for example "&cmd=1&p=3&s=1", or "" for a status poll.
---@param on_done function
function device.request(query, on_done)
  local address = device.address();
  if address == "" then
    device.set_online(false);
    device.report("No IP address set");
    on_done(false);
    return;
  end
  local url = string.format("%s://%s/%s?components=1%s", device.protocol, address, device.status_page, query);
  log.tx(url);
  HttpClient.Download({
    Url = url,
    Headers = device.headers(),
    Timeout = http_timeout,
    EventHandler = function(tbl, code, data, err)
      log.rx(tostring(code) .. " " .. tostring(err or ""));
      if code == 200 then
        device.set_online(true);
        if not device.apply_feedback(data) then
          log.error("Reply is not a status reply, check the Status Page property");
        end
        on_done(true);
        return;
      end
      device.set_online(false);
      if code == 401 then
        device.report("Login failed (401), check username and password");
      else
        device.report("HTTP error " .. tostring(code) .. " " .. tostring(err or ""));
      end
      on_done(false);
    end,
  });
end

--- Runs the next queued job unless a request is in flight.
function device.pump()
  if device.busy then
    return;
  end
  local job = table.remove(device.queue, 1);
  if job == nil then
    return;
  end
  device.busy = true;
  device.request(job.query, function(ok)
    if job.on_done then
      job.on_done(ok);
    end
    local delay = job.delay or 0;
    if delay > 0 and #device.queue > 0 then
      Timer.CallAfter(device.release, delay);
    else
      device.release();
    end
  end);
end

function device.release()
  device.busy = false;
  device.pump();
end

---@param job table { query = string, delay = number|nil, on_done = function|nil }. `delay` is the
--- pause in seconds after this job, before the next job starts.
function device.enqueue(job)
  table.insert(device.queue, job);
  device.pump();
end

--- Reads the state of all ports. Skipped while commands are pending.
function device.poll()
  if device.busy or #device.queue > 0 then
    return;
  end
  device.enqueue({ query = "" });
end

--- Reads the state of all ports now, queued behind pending commands.
function device.refresh()
  device.enqueue({ query = "" });
end

--- Puts a port toggle back to the last state the device reported.
function device.restore_port(port)
  device.port_control(ctrl_port_power, port).Boolean = (device.known[port] == true);
end

--- Switches one port.
---@param port number 1-based port number.
---@param on boolean
function device.set_port(port, on)
  device.report(string.format("Switching port %d %s", port, on and "ON" or "OFF"));
  device.enqueue({
    query = string.format("&cmd=1&p=%d&s=%d", port, on and 1 or 0),
    on_done = function(ok)
      if not ok then
        device.restore_port(port);
      end
    end,
  });
end

--- Switches all ports one after the other, `device.step_delay` apart. All Off follows the
--- All Off Order property.
---@param on boolean
function device.switch_all(on)
  if device.sequence_active then
    device.report("Sequence already running");
    return;
  end
  if device.address() == "" then
    device.report("No IP address set");
    return;
  end
  device.sequence_active = true;

  local order = {};
  for port = 1, device.port_count do
    table.insert(order, port);
  end
  if not on and device.off_reverse then
    for i = 1, math.floor(#order / 2) do
      order[i], order[#order - i + 1] = order[#order - i + 1], order[i];
    end
  end

  local label = on and "ON" or "OFF";
  local failures = 0;
  for step, port in ipairs(order) do
    local last = (step == #order);
    device.enqueue({
      query = string.format("&cmd=1&p=%d&s=%d", port, on and 1 or 0),
      delay = last and 0 or device.step_delay,
      on_done = function(ok)
        if not ok then
          failures = failures + 1;
        end
        if last then
          device.sequence_active = false;
          if failures == 0 then
            device.report("All ports " .. label);
          else
            device.report("All " .. label .. " finished with " .. failures .. " error(s)");
          end
        else
          device.report(string.format("Switched port %d %s", port, label));
        end
      end,
    });
  end
end

--- Reads the device state and starts the poll timer.
function device.start()
  device.refresh();
  if device.poll_time > 0 then
    device.poll_timer.EventHandler = device.poll;
    device.poll_timer:Start(device.poll_time);
  end
end
