-- Runtime logic of the Main page: binds the controls to the device module.
startup.on_ready(function()
  Controls[ctrl_all_on].EventHandler = function()
    device.switch_all(true);
  end;
  Controls[ctrl_all_off].EventHandler = function()
    device.switch_all(false);
  end;

  -- A user or link write to a toggle switches that port. A script write, as in
  -- device.apply_feedback, does not run this handler.
  for port = 1, device.port_count do
    device.port_control(ctrl_port_power, port).EventHandler = function(ctrl)
      device.set_port(port, ctrl.Boolean);
    end;
  end

  for _, name in ipairs({ ctrl_ip_address, ctrl_username, ctrl_password }) do
    Controls[name].EventHandler = function()
      device.refresh();
    end;
  end

  device.start();
end);
