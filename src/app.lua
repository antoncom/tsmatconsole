-- Сервис Tsmatconsole - это бакенд для опции Веб-консоль АТ-команд GSM-модема.
-- В общем эта опция работает так:
-- 1. Пользователь заходит в веб-интерфейс роутера.
-- 2. Открывает окно "Консоль АТ-команд модема".
-- 3. В эту консоль пользователь вводит с клавиатуры произвольные АТ-команды (АТ+CSQ, AT+CREG? и т.п.).
-- 4. Веб-страница отправляет на роутер введённую АТ-команду посредством JSON-RPC запроса.
-- 5. Сервис Tsmodem, обеспечивающий работу с GSM-модемом по AT-протоколу, передает данную команду модему через порт /dev/ttyUSBx.
-- 6. Модем возвращает ответ согласно AT-protocol mannual.
-- 7. Сервис Tsmodem поднимает событие с именем "AT-ANSWER", которое содержит текст ответа.
-- 8. Сервис Tsmatconsole, будучи подписаным на события Tsmodem, получает этот текст в теле события.
-- 9. В завершении, сервис Tsmatconsole отправляет этот текст ответа обратно в веб-интерфейс пользователя посредством websocket.

local util = require "luci.util"
local ubus = require "ubus"
local uloop = require "uloop"
local sys  = require "luci.sys"

local if_debug = require("tsmatconsole.util").if_debug

local tsmatconsole = {}
tsmatconsole.session = ""							-- Ubus rpc session of that user who logged in the web UI.
tsmatconsole.modal = ""								-- "opened" or "closed" are only possible
tsmatconsole.conn = nil								-- Ubus connection
tsmatconsole.pipein_file = "/tmp/wspipein.fifo"     -- Gwsocket creates it


function tsmatconsole:init()
	tsmatconsole.conn = ubus.connect()
	if not tsmatconsole.conn then
		error("Failed to connect to ubus")
		if_debug("Failed to connect to ubus")
	else
		if_debug("Inited OK.")
	end
end

function tsmatconsole:subscribe_ubus()
	local sub = {
		notify = function(msg, name)
			--TODO
			-- получить ответ от BITCORD CONSOLE (fix the bug with 2 terminal JS instance)
			if(name == "AT-ANSWER") then

				if_debug('"AT-ANSWER" event got on subscription from Tsmodem')
				if_debug(msg)
				if_debug("------------------------------------------------")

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
