local util = require "luci.util"
local ubus = require "ubus"
local uloop = require "uloop"
local sys  = require "luci.sys"


local F = require 'posix.fcntl'
local U = require 'posix.unistd'

local tsmatconsole = {}
tsmatconsole.session = ""								-- Ubus rpc session of that user who logged in the web UI.
tsmatconsole.modal = ""								-- "opened" or "closed" are only possible
tsmatconsole.conn = nil								-- Ubus connection
tsmatconsole.fds = nil                                -- File descriptor
tsmatconsole.fds_ev = nil                             -- Event loop descriptor
tsmatconsole.pipeout_file = "/tmp/wspipeout.fifo"	    -- Gwsocket creates it
tsmatconsole.pipein_file = "/tmp/wspipein.fifo"       -- Gwsocket creates it


function tsmatconsole:init()
	if not tsmatconsole.fds then
		tsmatconsole.fds = F.open(tsmatconsole.pipeout_file, F.O_RDONLY + F.O_NONBLOCK)
		tsmatconsole.conn = ubus.connect()
		if not tsmatconsole.conn then
			error("Failed to connect to ubus")
		end
	end
end

function tsmatconsole:poll()
    if not tsmatconsole.fds_ev then
        tsmatconsole.fds_ev = uloop.fd_add(tsmatconsole.fds, function(ufd, events)
            local message_from_browser, shell_command = "", ""
            local ubus_response = {}

            message_from_browser, err, errcode = U.read(tsmatconsole.fds, 1024)

            if message_from_browser and (not err) then
				local web_browser_data = luci.jsonc.parse(message_from_browser)
				local driver_command = web_browser_data and web_browser_data["driver_command"] or nil

				if driver_command and driver_command == "driver-stop-automation" then
					ubus_response = util.ubus("tsmodem.driver", "automation", { ["mode"] = "stop" })
					tsmatconsole.session = web_browser_data and web_browser_data["ubus_rpc_session"] or ""
					tsmatconsole.modal = "opened"
				elseif driver_command and driver_command == "driver-start-automation" then
					ubus_response = util.ubus("tsmodem.driver", "automation", { ["mode"] = "run" })
					tsmatconsole.session = ""
					tsmatconsole.modal = "closed"
                else
					local at_command = web_browser_data and web_browser_data["AT_command"] or nil
					if at_command then
                    	ubus_response = util.ubus("tsmodem.driver", "send_at", { ["command"] = at_command })
					end
                end
            end

			if message_from_browser and (not err) then
				local ubus_response = {}
				local web_browser_data = luci.jsonc.parse(message_from_browser)
				local proto = web_browser_data and web_browser_data["proto"] or nil
				if proto and proto == "ubus" then
					local uuid = web_browser_data["uuid"]
					local obj = web_browser_data["obj"]
					local method = web_browser_data["method"]
					local params = web_browser_data["params"]
					ubus_response = util.ubus(obj, method, params) or {}
					ubus_response["uuid"] = uuid

					local shell_command = string.format("echo '%s' > %s", util.serialize_json(ubus_response), tsmatconsole.pipein_file)
					sys.process.exec({"/bin/sh", "-c", shell_command }, true, true, false)
				end
			end

        end, uloop.ULOOP_READ)
    end
end

function tsmatconsole:make_ubus()
	local ubus_methods = {
		["tsmodem.console"] = {
			session = {
				function(req, msg)
					-- if msg["modal"] == "opened" then
					-- 	tsmatconsole.modal = "opened"
					-- 	ubus_response = util.ubus("tsmodem.driver", "automation", { ["mode"] = "stop" })
					-- elseif msg["modal"] == "closed" then
					-- 	tsmatconsole.modal = "closed"
					-- 	ubus_response = util.ubus("tsmodem.driver", "automation", { ["mode"] = "run" })
					-- end
					local resp = {
						["ubus_rpc_session"] = tsmatconsole.session,
						["modal"] = tsmatconsole.modal
					}
					tsmatconsole.conn:reply(req, resp);
				end, {id = ubus.INT32, msg = ubus.STRING }
			},
			send_sms = {
				function(req, msg)
					local resp = {
						["send_sms_resp"] = "Empty response",
					}
					if msg["phone_number"] then 
						-- Выполнить АТ-команду для отправки смс
						--util.ubus("tsmodem.driver", "send_at", {"command":"AT+CMGS=+79170660867"})
						resp["send_sms_resp"] = "SMS Send"
					end
					tsmatconsole.conn:reply(req, resp);
				end, {id = ubus.INT32, msg = ubus.STRING }
			},
		}
	}
	tsmatconsole.conn:add( ubus_methods )

end


function tsmatconsole:subscribe_ubus()
	local sub = {
		notify = function(msg, name)
			--TODO
			-- получить ответ от BITCORD CONSOLE (fix the bug with 2 terminal JS instance)
			print(msg["resp"])
			print("tsmatconsole NOTIFY== 2 ==", util.serialize_json({ module = "tsmatconsole", result = msg["answer"]}), name)
			if(name == "AT-ANSWER") then
				local shell_command = string.format("echo '%s' > %s", util.serialize_json({
					module = "tsmatconsole",
					AT_answer = msg["answer"]
				}), tsmatconsole.pipein_file)
				sys.process.exec({"/bin/sh", "-c", shell_command }, true, true, false)
			elseif(name == "SMS_send_result") then
				local shell_command = string.format("echo '%s' > %s", util.serialize_json({
					module = "tsmatconsole",
					SMS_send_result = msg["resp"]
				}), tsmatconsole.pipein_file)
				sys.process.exec({"/bin/sh", "-c", shell_command }, true, true, false)
			end
		end
	}
    tsmatconsole.conn:subscribe("tsmodem.driver", sub)
end


tsmatconsole:init()
uloop.init()
tsmatconsole:make_ubus()
tsmatconsole:subscribe_ubus()
tsmatconsole:poll()
uloop.run()
