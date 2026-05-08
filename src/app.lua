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
tsmatconsole.pipein_file = "/tmp/wspipein.fifo"       -- Gwsocket creates it


function tsmatconsole:init()
	tsmatconsole.conn = ubus.connect()
	if not tsmatconsole.conn then
		error("Failed to connect to ubus")
	end
end

function tsmatconsole:subscribe_ubus()
	local sub = {
		notify = function(msg, name)
			--TODO
			-- получить ответ от BITCORD CONSOLE (fix the bug with 2 terminal JS instance)
			if(name == "AT-ANSWER") then
				print(msg["resp"])
				print("tsmatconsole NOTIFY== 2 ==", util.serialize_json({ module = "tsmatconsole", result = msg["answer"]}), name)
				local shell_command = string.format("echo '%s' > %s", util.serialize_json({
					module = "tsmatconsole",
					AT_answer = msg["answer"]
				}), tsmatconsole.pipein_file)
				sys.process.exec({"/bin/sh", "-c", shell_command }, true, true, false)
			end
		end
	}
    tsmatconsole.conn:subscribe("tsmodem.driver", sub)
end


tsmatconsole:init()
uloop.init()
tsmatconsole:subscribe_ubus()
uloop.run()
