-- Controls of the Main page.
local port_count = port_count_from(props);

control_kit.text(ctrls, ctrl_ip_address, 1, { PrettyName = "Connection~IP Address" });
control_kit.text(ctrls, ctrl_username, 1, { PrettyName = "Connection~Username" });
control_kit.text(ctrls, ctrl_password, 1, { PrettyName = "Connection~Password" });
control_kit.readout(ctrls, ctrl_status, 1, { PrettyName = "Connection~Status" });
control_kit.led(ctrls, ctrl_online, 1, { PrettyName = "Connection~Online" });

control_kit.trigger(ctrls, ctrl_all_on, 1, { PrettyName = "Power~All On" });
control_kit.trigger(ctrls, ctrl_all_off, 1, { PrettyName = "Power~All Off" });

-- One element per port: "port_name 1" .. "port_name N", "port_power 1" .. "port_power N".
control_kit.readout(ctrls, ctrl_port_name, port_count, { PrettyName = "Ports~Name" });
control_kit.toggle(ctrls, ctrl_port_power, port_count, { PrettyName = "Ports~Power" });
